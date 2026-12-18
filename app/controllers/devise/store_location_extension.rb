# frozen_string_literal: true

module Devise
  # Useful helpers additions to Devise::Controllers::StoreLocation
  module StoreLocationExtension
    extend ActiveSupport::Concern

    included do
      def extra_query_params
        params.permit(:prefill_token, :test).to_h
      end

      # A variant of `stored_location_for` which doesn't delete the stored path.
      def get_stored_location_for(resource_or_scope)
        session[stored_location_key_for(resource_or_scope)]
      end

      helper_method :get_stored_location_for

      # Delete the url stored in the session for the given scope.
      def clear_stored_location_for(resource_or_scope)
        forget_stored_location_email(resource_or_scope)
        session.delete(stored_location_key_for(resource_or_scope))
      end
    end
  end
end
