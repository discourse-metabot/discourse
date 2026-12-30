# frozen_string_literal: true

# Spike: people who aren't staff but have a role (CollaboratorRole), or, with
# `permission`, anyone whose roles give them that one.
class CollaboratorConstraint
  def initialize(permission: nil, html: false)
    @permission = permission
    @html = html
  end

  def matches?(request)
    return false if @html && request.format&.json?
    user = CurrentUser.lookup_from_env(request.env)
    return false if user.nil?
    return user.guardian.has_collaborator_permission?(@permission) if @permission
    !user.staff? && user.guardian.is_collaborator?
  rescue Discourse::InvalidAccess, Discourse::ReadOnly
    false
  end
end
