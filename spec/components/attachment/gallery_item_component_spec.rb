# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Attachment::GalleryItemComponent, type: :component do
  let_it_be(:instructeur) { create(:instructeur) }
  let_it_be(:public_type_de_champs) { [{ type: :piece_justificative }] }
  let_it_be(:private_type_de_champs) { [{ type: :piece_justificative }] }
  let_it_be(:procedure) { create(:procedure, :published, public_type_de_champs:, private_type_de_champs:) }
  let(:dossier) { create(:dossier, :accepte, :with_populated_champs, :with_populated_annotations, :with_attestation_acceptation, procedure:) }
  let(:filename) { attachment.blob.filename.to_s }

  let(:component) { described_class.new(attachment:) }

  subject { render_inline(component).to_html }

  context "when attachment is from a public piece justificative champ" do
    let(:champ) do
      dossier.champ_data.where(private: false).first
    end
    let(:libelle) { champ.libelle }
    let(:attachment) { champ.piece_justificative_file.attachments.first }

    # Correspond au cas standard où le blob est créé avant le dépôt du dossier
    before { dossier.touch(:depose_at) }

    it "displays libelle, link, tag and renders title" do
      expect(subject).to have_text(libelle)
      expect(subject).not_to have_text('Pièce jointe au message')
      expect(subject).to have_link(filename)
      expect(subject).to have_text('Dossier usager')
    end

    it "displays when gallery item has been added" do
      expect(subject).to have_text('Ajoutée le')
      expect(subject).not_to have_css('.highlighted')
      expect(subject).to have_text(I18n.l(attachment.record.created_at, format: :short_with_time))
    end

    context "when gallery item has been updated" do
      # un nouveau blob est créé après modification d’un champ pièce justificative
      before { attachment.blob.touch(:created_at) }

      it 'displays the right text' do
        expect(subject).to have_text('Modifiée le')
      end
    end
  end

  context "when attachment is from a private piece justificative champ" do
    let(:annotation) do
      dossier.champ_data.where(private: true).first
    end
    let(:libelle) { annotation.libelle }
    let(:attachment) { annotation.piece_justificative_file.attachments.first }

    # Correspond au cas standard où le blob est créé avant le dépôt du dossier
    before { dossier.touch(:depose_at) }

    it "displays libelle, link, tag and renders title" do
      expect(subject).to have_text(libelle)
      expect(subject).to have_link(filename)
      expect(subject).to have_text('Annotation privée')
    end

    it "displays when gallery item has been added" do
      expect(subject).to have_text('Ajoutée le')
      expect(subject).not_to have_css('.highlighted')
      expect(subject).to have_text(I18n.l(attachment.record.created_at, format: :short_with_time))
    end
  end

  context "when attachment is from a commentaire" do
    let(:commentaire) { create(:commentaire, :with_file, dossier: dossier) }
    let(:attachment) { commentaire.piece_jointe.first }

    before { attachment.blob.update!(virus_scan_result: ActiveStorage::VirusScanner::SAFE) }

    context 'from an usager' do
      it "displays a generic libelle, link, tag and renders title" do
        expect(subject).to have_text('Pièce jointe au message')
        expect(subject).to have_link(filename)
        expect(subject).to have_text('Messagerie (usager)')
      end
    end

    context 'from an instructeur' do
      before { commentaire.update!(instructeur:) }
      it "displays the right tag" do
        expect(subject).to have_text('Messagerie (instructeur)')
      end
    end

    context 'from an expert' do
      let(:expert) { create(:expert) }
      before { commentaire.update!(expert:) }
      it "displays the right tag" do
        expect(subject).to have_text('Messagerie (expert)')
      end
    end
  end

  context "when attachment is from a justificatif motivation" do
    let(:fake_justificatif) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }
    let(:attachment) { dossier.justificatif_motivation.attachment }

    before do
      dossier.update!(justificatif_motivation: fake_justificatif)
      attachment.blob.update!(virus_scan_result: ActiveStorage::VirusScanner::SAFE)
    end

    it "displays a generic libelle, link, tag and renders title" do
      expect(subject).to have_text('Justificatif de décision')
      expect(subject).to have_link(filename)
      expect(subject).to have_text('Pièce jointe à la décision')
    end
  end

  context "when attachment is from an acceptation attestation" do
    let(:attestation_pdf) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }
    let(:attachment) { dossier.attestation.pdf }

    it "displays a generic libelle, link, tag and renders title" do
      expect(subject).to have_text('Attestation d’acceptation')
      expect(subject).to have_link(filename)
      expect(subject).to have_text('Attestation de décision')
    end
  end

  context "when attachment is from an refus attestation" do
    let(:attestation_pdf) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }
    let(:attachment) { dossier.attestation.pdf }

    before { dossier.update!(state: :refuse) }

    it "displays a generic libelle, link, tag and renders title" do
      expect(subject).to have_text('Attestation de refus')
      expect(subject).to have_link(filename)
      expect(subject).to have_text('Attestation de décision')
    end
  end

  context "when attachment is from a sans_suite dossier attestation (orphaned)" do
    let(:attachment) { dossier.attestation.pdf }

    before { dossier.update_column(:state, :sans_suite) }

    it "renders without error" do
      expect(subject).to have_link(filename)
      expect(subject).to have_css('.fr-text--sm', text: 'Attestation')
    end
  end

  context "when attachment is from an avis" do
    context 'from an instructeur' do
      let(:attachment) { avis.with_file.introduction_file.attachment }

      it "displays a generic libelle, link, tag and renders title" do
        expect(subject).to have_text('Pièce jointe à l’avis')
        expect(subject).to have_link(filename)
        expect(subject).to have_text('Avis externe (instructeur)')
      end
    end

    context 'from an expert' do
      let(:avis) { create(:avis, :with_piece_justificative, dossier: dossier) }
      let(:attachment) { avis.piece_justificative_file.attachment }

      it "displays the right tag" do
        expect(subject).to have_text('Avis externe (expert)')
      end
    end
  end
end
