# frozen_string_literal: true

class Champs::ChampController < ApplicationController
  before_action :authenticate_logged_user!
  before_action :set_champ
  after_action :verify_authorized

  private

  def find_champ
    dossier = Dossier.with_revision.includes(:champ_data).find(params[:dossier_id])
    authorize dossier, :read?
    @dossier = dossier

    # A row added by the usager since the dossier was submitted only exists on
    # their buffer stream, which lays out the annotations of the main stream too.
    dossier.with_update_stream(current_user)
    champ = dossier.champ(champ_public_id)
    dossier.with_main_stream if champ.private?

    # The stream switch and the preloads reset the champs: `champ` only says which one to get.
    if champ.repetition?
      DossierPreloader.load_one(dossier, pj_template: true)
      dossier.champ(champ.public_id)
    else
      dossier.with_champs if champ.public? && champ.type_de_champ.enclosing_repetition&.min_repetitions?
      dossier.champ_for_update(champ.type_de_champ, row_id: champ.row_id, updated_by: current_user.email)
    end
  end

  def champ_public_id = champ_public_id_param

  def set_champ
    @champ = find_champ
    authorize @champ, permission, policy_class:
  end

  def permission
    return :update_annotation? if @champ.private?
    :update?
  end
end
