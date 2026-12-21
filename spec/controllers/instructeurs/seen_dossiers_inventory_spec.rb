# frozen_string_literal: true

# A session counts the distinct dossiers its instructeur has seen (AGENTS.md,
# Security). Nothing can tell whether a new screen shows dossier data, so every
# instructeur route is filed here by hand: a route missing from the inventory
# fails until someone decides where it goes.
describe 'the seen dossiers inventory of the instructeur routes' do
  inventory = {
    # Counts the dossiers it shows: through @dossier and the after_action of
    # Instructeurs::InstructeurController, or by calling count_seen_dossiers! itself.
    counted: {
      'instructeurs/champs' => %w[edit update],
      'instructeurs/dossiers' => %w[
        annotation annotations_privees apercu_attestation archive avis avis_new bilans_bdf create_avis
        create_commentaire destroy dossier_labels extend_conservation extend_conservation_and_restore
        follow geo_data instruction_modal messagerie passer_en_instruction pending_correction
        personnes_impliquees pieces_jointes print proposition rdv_connection reaffectation rendez_vous
        repasser_en_construction repasser_en_instruction send_to_instructeurs show
        show_submitted_revision telecharger_pjs terminer unarchive unfollow update_annotations
      ],
      'instructeurs/edit' => %w[champ show submit update validate],
      'instructeurs/export_templates' => %w[create edit new preview update],
      'instructeurs/procedures' => %w[apercu display_notifications show],
      'instructeurs/rdvs' => %w[create],
      'recherche' => %w[index],
    },
    # Shows no dossier the session has not counted already: counters, settings,
    # redirects, or an action on a dossier that is already open.
    nothing_new: {
      'instructeurs/avis' => %w[remind revoquer],
      'instructeurs/batch_operations' => %w[
        batch_instruction_modal batch_labels_menu create create_batch_avis create_batch_commentaire
        create_batch_labels
      ],
      'instructeurs/commentaires' => %w[cancel_correction destroy],
      'instructeurs/contact_informations' => %w[create destroy edit new update],
      'instructeurs/dossiers' => %w[next previous reaffecter restore],
      'instructeurs/export_banners' => %w[destroy],
      'instructeurs/export_templates' => %w[destroy],
      'instructeurs/groupe_instructeurs' => %w[
        add_instructeurs add_signature index preview_attestation_acceptation remove_instructeur show
      ],
      'instructeurs/procedure_presentation' => %w[
        clear_all_filters customize_filters persist_filters refresh_filters reset_to_admin_default
        toggle_filters_expanded update update_filter
      ],
      'instructeurs/procedures' => %w[
        administrateurs counters create_multiple_commentaire_for_brouillons deleted_dossiers
        email_usagers export_templates history index notification_preferences order_positions
        polling_batch_operation select_procedure stats synthese update_badge_notifications
        update_email_notifications update_order_positions
      ],
      'instructeurs/rdv_connections' => %w[destroy show],
    },
    # Exports and archives hand out dossiers in bulk and are not counted yet:
    # the file is fetched through a blob url, away from these actions.
    not_counted_yet: {
      'instructeurs/archives' => %w[create index],
      'instructeurs/export_banners' => %w[polling],
      'instructeurs/procedures' => %w[download_export exports],
    },
  }

  filed = inventory.values.flat_map do |actions_by_controller|
    actions_by_controller.flat_map { |controller, actions| actions.map { "#{controller}##{it}" } }
  end

  let(:routed) do
    Rails.application.routes.routes
      .filter_map { it.defaults.values_at(:controller, :action) }
      .filter { |controller, _| controller&.start_with?('instructeurs/') || controller == 'recherche' }
      .map { it.join('#') }
      .uniq
  end

  it 'files every instructeur route, once, and no route that is gone' do
    expect(routed - filed).to be_empty, "file these routes in #{__FILE__}: #{(routed - filed).join(', ')}"
    expect(filed - routed).to be_empty, "these routes are gone, remove them from #{__FILE__}: #{(filed - routed).join(', ')}"
    expect(filed.tally.filter { |_, times| times > 1 }.keys).to be_empty
  end
end
