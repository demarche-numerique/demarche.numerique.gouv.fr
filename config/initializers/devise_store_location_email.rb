# frozen_string_literal: true

# An email can be tied to the "return to" URL. Another account signing in still goes
# to the page, but without the prefilled dossier:
#
#   user_return_to       = /commencer/x?prefill_token=T
#   user_return_to_email = a@exemple.fr
#
#   a@exemple.fr signs in -> /commencer/x?prefill_token=T
#   b@exemple.fr signs in -> /commencer/x
#
# Prepended onto the shared StoreLocation module, like StoreLocationCap, to cover
# Devise::FailureApp too.
module Devise
  module Controllers
    module StoreLocationEmail
      def store_location_for(resource_or_scope, location)
        stored = super
        forget_stored_location_email(resource_or_scope) if stored
        stored
      end

      def stored_location_for(resource_or_scope)
        location = super
        email = stored_location_email_for(resource_or_scope)
        forget_stored_location_email(resource_or_scope) if is_navigational_format?

        return location if location.nil? || email.nil? || email == account_email(resource_or_scope)

        without_prefill_token(location)
      end

      def tie_stored_location_to_email(resource_or_scope, email)
        session[stored_location_email_key_for(resource_or_scope)] = email
      end

      def stored_location_email_for(resource_or_scope)
        session[stored_location_email_key_for(resource_or_scope)]
      end

      private

      def forget_stored_location_email(resource_or_scope)
        session.delete(stored_location_email_key_for(resource_or_scope))
      end

      def stored_location_email_key_for(resource_or_scope)
        "#{stored_location_key_for(resource_or_scope)}_email"
      end

      def account_email(resource_or_scope)
        account = resource_or_scope.is_a?(Symbol) ? warden.user(resource_or_scope) : resource_or_scope
        account&.email
      end

      def without_prefill_token(location)
        uri = URI(location)
        uri.query = Rack::Utils.parse_nested_query(uri.query).except('prefill_token').to_query.presence
        uri.to_s
      end
    end
  end
end

Devise::Controllers::StoreLocation.prepend(Devise::Controllers::StoreLocationEmail)
