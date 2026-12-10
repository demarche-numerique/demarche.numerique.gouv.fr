# frozen_string_literal: true

class SwitchDomainBannerComponent < ApplicationComponent
  attr_reader :user

  def initialize(user:)
    @user = user
  end

  def render?
    return false unless helpers.switch_domain_enabled?(request)
    return false if requested_from_new_domain?

    true
  end

  def auto_switch?
    helpers.auto_switch_domain?(request, user.present?)
  end

  def manual_switch?
    helpers.app_host_legacy?(request) && user.present?
  end

  def new_host_url
    stored_location = helpers.get_stored_location_for(:user)

    # don't work on any controller
    # user was not signed on ds.fr,  ut may be signed on demarche.numerique.gouv
    return "//#{ApplicationHelper::APP_HOST}#{stored_location}" if stored_location.present?

    helpers.url_for(url_options)
  end

  # Built in Ruby: template indentation would add a leading space after the notice icon
  def notice_title
    detail = if manual_switch?
      t(".follow_link")
    elsif auto_switch?
      tag.span(t(".detected_error"), id: "banner_auto_switch_error", class: "hidden")
    end

    safe_join([t(".message_new_domain"), " ", helpers.link_to("demarche.numerique.gouv.fr", new_host_url), ". ", detail]) # rubocop:disable DS/ApplicationName
  end

  # json_escape: the stored location must not close the inline </script>
  def new_host_url_js
    ERB::Util.json_escape(new_host_url.to_json).html_safe # rubocop:disable Rails/OutputSafety
  end

  private

  def requested_from_new_domain?
    Current.host == ApplicationHelper::APP_HOST
  end

  def url_options
    { params: request.query_parameters.except(:switch_domain) }.merge(host: ApplicationHelper::APP_HOST)
  end
end
