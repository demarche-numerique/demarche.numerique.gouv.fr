# frozen_string_literal: true

module Administrateurs
  class APITokenTransfersController < AdministrateurController
    before_action :set_owned_api_token, only: [:new, :create]
    before_action :ensure_transferable, only: [:new, :create]

    def new
      set_recipients
    end

    def create
      recipient = Administrateur.find_by(id: params[:recipient_id])

      if recipient.present? && @api_token.propose_transfer!(recipient, by: current_administrateur)
        redirect_to edit_admin_api_token_path(@api_token), notice: t('.proposed', email: recipient.email)
      else
        set_recipients
        @recipient_error = t('.choose_a_recipient')
        render :new, status: :unprocessable_content
      end
    end

    private

    def set_owned_api_token
      @api_token = current_administrateur.api_tokens.find(params[:api_token_id])
    end

    def ensure_transferable
      if !@api_token.transferable?
        redirect_to edit_admin_api_token_path(@api_token), alert: t('administrateurs.api_token_transfers.not_transferable')
      end
    end

    def set_recipients
      missing_counts = @api_token.missing_procedure_count_by_co_administrator
      @eligible_administrators = missing_counts.filter { |_, missing| missing.zero? }.keys
    end
  end
end
