import Component from "@glimmer/component";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import getURL from "discourse/lib/get-url";
import { i18n } from "discourse-i18n";

export default class ChatRetentionReminderText extends Component {
  @service currentUser;
  @service siteSettings;

  get type() {
    return this.args.type ?? "long";
  }

  get #chatSettingsLink() {
    const label = i18n("chat.retention_reminders.chat_settings");
    if (this.currentUser?.admin) {
      const url = getURL("/admin/site_settings/category/chat");
      return `<a href="${url}">${label}</a>`;
    }
    return label;
  }

  get text() {
    const opts = { chatSettingsLink: this.#chatSettingsLink };
    const count = this.#countForChannelType;

    if (this.#hasChannelRetention && this.type === "long") {
      return count > 0
        ? i18n("chat.retention_reminders.channel_long", { count })
        : i18n("chat.retention_reminders.channel_indefinitely_long");
    }

    if (count > 0) {
      return trustHTML(
        i18n(`chat.retention_reminders.${this.type}`, { ...opts, count })
      );
    } else {
      return trustHTML(
        i18n(`chat.retention_reminders.indefinitely_${this.type}`, opts)
      );
    }
  }

  get #hasChannelRetention() {
    return (
      this.args.channel.isCategoryChannel &&
      this.args.channel.retentionDays != null
    );
  }

  get #countForChannelType() {
    if (this.args.channel.isDirectMessageChannel) {
      return this.siteSettings.chat_dm_retention_days;
    }

    return (
      this.args.channel.retentionDays ??
      this.siteSettings.chat_channel_retention_days
    );
  }

  <template>
    <span class="chat-retention-reminder-text">
      {{this.text}}
    </span>
  </template>
}
