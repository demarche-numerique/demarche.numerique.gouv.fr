# frozen_string_literal: true

module Instructeurs
  class ContactInformationsController < InstructeurController
    def new
      assign_procedure_and_groupe_instructeur
      @contact_information = @groupe_instructeur.build_contact_information
    end

    def create
      assign_procedure_and_groupe_instructeur
      @contact_information = @groupe_instructeur.build_contact_information(contact_information_params)
      if @contact_information.save
        redirect_to instructeur_groupe_path(@procedure, @groupe_instructeur), notice: t("shared.groupe_instructeurs.contact_information_flash.created")
      else
        flash.now.alert = @contact_information.errors.full_messages
        render :new, status: :unprocessable_content
      end
    end

    def edit
      assign_procedure_and_groupe_instructeur
      @contact_information = @groupe_instructeur.contact_information
    end

    def update
      assign_procedure_and_groupe_instructeur
      @contact_information = @groupe_instructeur.contact_information
      if @contact_information.update(contact_information_params)
        redirect_to instructeur_groupe_path(@procedure, @groupe_instructeur), notice: t("shared.groupe_instructeurs.contact_information_flash.updated")
      else
        flash.now.alert = @contact_information.errors.full_messages
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      assign_procedure_and_groupe_instructeur
      @groupe_instructeur.contact_information.destroy
      redirect_to instructeur_groupe_path(@procedure, @groupe_instructeur), notice: t("shared.groupe_instructeurs.contact_information_flash.destroyed")
    end

    private

    def assign_procedure_and_groupe_instructeur
      @procedure = current_instructeur.procedures.find(params[:procedure_id])
      @groupe_instructeur = @procedure.groupe_instructeurs
        .merge(current_instructeur.groupe_instructeurs)
        .find(params[:groupe_id])
    end

    def contact_information_params
      params.require(:contact_information).permit(:nom, :email, :contact_link, :telephone, :horaires, :adresse)
    end
  end
end
