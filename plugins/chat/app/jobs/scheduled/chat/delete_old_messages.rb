# frozen_string_literal: true

module Jobs
  module Chat
    class DeleteOldMessages < ::Jobs::Scheduled
      daily at: 0.hours

      def execute(args = {})
        return if !SiteSetting.chat_enabled

        delete_public_channel_messages
        delete_dm_channel_messages
      end

      private

      def delete_public_channel_messages
        ::Chat::CategoryChannel
          .where(retention_days: 1..)
          .find_each do |channel|
            ::Chat::MessageDestroyer.new.destroy_in_batches(
              deletable_messages(channel.retention_days).where(chat_channel_id: channel.id),
            )
          end

        return unless valid_day_value?(:chat_channel_retention_days)

        ::Chat::MessageDestroyer.new.destroy_in_batches(
          deletable_messages(::SiteSetting.chat_channel_retention_days).in_public_channel.where(
            chat_channel: {
              retention_days: nil,
            },
          ),
        )
      end

      def delete_dm_channel_messages
        return unless valid_day_value?(:chat_dm_retention_days)

        ::Chat::MessageDestroyer.new.destroy_in_batches(
          deletable_messages(::SiteSetting.chat_dm_retention_days).in_dm_channel,
        )
      end

      def deletable_messages(days)
        ::Chat::Message
          .with_deleted
          .created_before(days.days.ago)
          .where.not(id: ::Chat::PinnedMessage.select(:chat_message_id))
      end

      def valid_day_value?(setting_name)
        (::SiteSetting.public_send(setting_name) || 0).positive?
      end
    end
  end
end
