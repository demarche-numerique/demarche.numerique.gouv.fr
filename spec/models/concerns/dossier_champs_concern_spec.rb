# frozen_string_literal: true

RSpec.describe DossierChampsConcern do
  # Defined as methods (not `let`) so `let_it_be` can call them from its
  # before_all context, while nested contexts can still shadow them with `let`.
  def public_default_type_de_champs
    [
      { type: :text, libelle: "Un champ text", stable_id: 99 },
      { type: :text, libelle: "Un autre champ text", stable_id: 991 },
      { type: :yes_no, libelle: "Un champ yes no", stable_id: 992 },
      { type: :repetition, libelle: "Un champ répétable", stable_id: 993, mandatory: true, children: [{ type: :text, libelle: 'Nom', stable_id: 994 }] },
    ]
  end

  def private_default_type_de_champs
    [
      { type: :text, libelle: "Une annotation", stable_id: 995 },
    ]
  end

  # Building this procedure and its dossier costs ~130ms, and most examples
  # want the exact same shape, so they are built once for the whole file.
  # `refind` (rather than `reload`) is required: these examples leave state on
  # the instance that a reload would not clear — `with_update_stream(user)`
  # without a block pins @stream, and champ_data association targets are
  # reassigned in place.
  let_it_be(:default_procedure, refind: true) do
    create(:procedure, public_type_de_champs: public_default_type_de_champs, private_type_de_champs: private_default_type_de_champs)
  end
  let_it_be(:default_dossier, refind: true) { create(:dossier, procedure: default_procedure) }

  let(:public_type_de_champs) { public_default_type_de_champs }
  let(:private_type_de_champs) { private_default_type_de_champs }

  # Contexts that override the champ lists (or `procedure`/`dossier`
  # themselves) build their own records; everyone else shares the default.
  let(:procedure) do
    if [public_type_de_champs, private_type_de_champs] == [public_default_type_de_champs, private_default_type_de_champs]
      default_procedure
    else
      create(:procedure, public_type_de_champs:, private_type_de_champs:)
    end
  end
  let(:dossier) { procedure == default_procedure ? default_dossier : create(:dossier, procedure:) }

  # Mirrors how the champs controller assigns a form payload: one
  # champ_for_update per public_id, then assign_attributes on the result.
  def assign_champs_attributes(attributes, scope: :public)
    attributes.each do |public_id, champ_attributes|
      champ = if scope == :private
        dossier.private_champ_for_update(public_id, updated_by: dossier.user.email)
      else
        dossier.public_champ_for_update(public_id, updated_by: dossier.user.email)
      end

      champ.assign_attributes(champ_attributes)
    end
  end

  describe "#find_type_de_champ_by_stable_id" do
    it "finds a public type de champ" do
      expect(dossier.find_type_de_champ_by_stable_id(992, :public).libelle).to eq("Un champ yes no")
    end

    it "finds a private type de champ" do
      expect(dossier.find_type_de_champ_by_stable_id(995, :private).libelle).to eq("Une annotation")
    end

    it "searches the whole revision when no scope is given" do
      expect(dossier.find_type_de_champ_by_stable_id(992).libelle).to eq("Un champ yes no")
      expect(dossier.find_type_de_champ_by_stable_id(995).libelle).to eq("Une annotation")
    end

    it "does not find a champ outside the requested scope" do
      expect(dossier.find_type_de_champ_by_stable_id(995, :public)).to be_nil
      expect(dossier.find_type_de_champ_by_stable_id(992, :private)).to be_nil
    end

    it "accepts a stable id given as a string, as public_id parsing produces" do
      expect(dossier.find_type_de_champ_by_stable_id("992", :public).libelle).to eq("Un champ yes no")
    end

    it "returns nil for an unknown stable id" do
      expect(dossier.find_type_de_champ_by_stable_id(1234567)).to be_nil
    end
  end

  describe "#find_type_de_champ_by_public_id!" do
    it "returns the type de champ without a row outside a repetition" do
      type_de_champ, row_id = dossier.find_type_de_champ_by_public_id!("992", :public)

      expect([type_de_champ.libelle, row_id]).to eq(["Un champ yes no", nil])
    end

    it "returns the row_id of a champ inside a repetition" do
      type_de_champ, row_id = dossier.find_type_de_champ_by_public_id!("994-01J", :public)

      expect([type_de_champ.libelle, row_id]).to eq(["Nom", "01J"])
    end

    it "raises for an unknown stable id, carrying the public_id of the orphaned input" do
      expect { dossier.find_type_de_champ_by_public_id!("1234567-01J", :public) }
        .to raise_error(DossierChampsConcern::ChampNotInRevisionError) { expect(it.public_id).to eq("1234567-01J") }
    end

    it "raises when the champ exists but outside the requested scope" do
      expect { dossier.find_type_de_champ_by_public_id!("995", :public) }
        .to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end
  end

  # A tab still showing a form whose champ a newly published revision removed keeps
  # autosaving it; the dossier has since been rebased onto the new revision.
  describe "#public_champ_for_update on a champ removed from the revision" do
    it "raises instead of dereferencing nil" do
      expect { dossier.public_champ_for_update("1234567", updated_by: 'user@x.fr') }
        .to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end
  end

  describe "#champ" do
    let(:repetition) { dossier.champ("993") }

    it "finds a champ of either side by its public id, laid out" do
      expect(dossier.champ("99")).to equal(dossier.public_champs.first)
      expect(dossier.champ(995)).to equal(dossier.private_champs.first)
      expect(repetition.rows.size).to eq(1)
    end

    it "finds the champ of a row" do
      row = repetition.rows.first

      expect(dossier.champ("994-#{row.id}")).to equal(row.children.first)
    end

    it "raises for a row the dossier does not have" do
      expect { dossier.champ("994-01J") }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end

    it "raises for a row on a champ outside any repetition, and for no row on a champ within one" do
      expect { dossier.champ("99-#{repetition.row_ids.first}") }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
      expect { dossier.champ("994") }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end

    it "raises for the champ marking a row" do
      expect { dossier.champ("993-#{repetition.row_ids.first}") }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end

    it "raises for a champ that is not in the revision" do
      expect { dossier.champ("1234567") }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end
  end

  describe "#public_champ" do
    it "finds the champ of a row, without writing it" do
      row_id = dossier.champ("993").row_ids.first

      expect { dossier.public_champ("994-#{row_id}") }.not_to change { dossier.champ_data.reload.size }
      expect(dossier.public_champ("994-#{row_id}")).to have_attributes(stable_id: 994, row_id:, public?: true)
    end

    it "raises for an annotation" do
      expect { dossier.public_champ("995") }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end
  end

  describe "#private_champ" do
    it "finds the annotation" do
      expect(dossier.private_champ("995")).to have_attributes(stable_id: 995, private?: true)
    end

    it "raises for a public champ" do
      expect { dossier.private_champ("99") }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end
  end

  describe "#stable_id_in_revision?" do
    it "accepts an integer or a string, and rejects an unknown stable id" do
      expect(dossier.stable_id_in_revision?(99)).to be(true)
      expect(dossier.stable_id_in_revision?("99")).to be(true)
      expect(dossier.stable_id_in_revision?(1234567)).to be(false)
    end
  end

  describe "#champ, projected from the champ data" do
    let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(99) }
    let(:type_de_champ_private) { dossier.find_type_de_champ_by_stable_id(995) }
    let(:row_ids) { dossier.champ("993").row_ids }

    context "public champ" do
      let(:row_id) { nil }
      subject { dossier.champ(type_de_champ_public.public_id(row_id)) }

      it { is_expected.to be_persisted }

      it "projects a stored champ on the dossier laying it out" do
        fresh_dossier = Dossier.find(dossier.id)
        champ = fresh_dossier.with_update_stream(dossier.user).champ("99")

        expect(champ.dossier).to equal(fresh_dossier)
      end

      context "in repetition" do
        let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(994) }
        let(:row_id) { row_ids.first }

        it "projects a new record carrying the row_id" do
          expect(subject).to be_new_record
          expect(subject.row_id).to eq(row_id)
        end

        it "projects the same instance until the champs change" do
          expect(dossier.champ(type_de_champ_public.public_id(row_id))).to equal(subject)

          dossier.champ_for_update(type_de_champ_public, row_id:, updated_by: 'test')

          expect(dossier.champ(type_de_champ_public.public_id(row_id))).to be_persisted
        end
      end

      context "missing champ" do
        before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all; dossier.reload }

        it "builds a new champ of the right type with a fallback updated_at" do
          expect(subject).to be_new_record
          expect(subject).to be_a(Champs::TextChamp)
          expect(subject.updated_at).not_to be_nil
        end

        context "in repetition" do
          let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(994) }
          let(:row_id) { row_ids.first }

          it "builds a new champ carrying the row_id" do
            expect(subject).to be_new_record
            expect(subject).to be_a(Champs::TextChamp)
            expect(subject.row_id).to eq(row_id)
            expect(subject.updated_at).not_to be_nil
          end
        end
      end
    end

    context "private champ" do
      subject { dossier.champ(type_de_champ_private.public_id(nil)) }

      it { is_expected.to be_persisted }

      context "missing champ" do
        before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all; dossier.reload }

        it "builds a new champ of the right type with a fallback updated_at" do
          expect(subject).to be_new_record
          expect(subject).to be_a(Champs::TextChamp)
          expect(subject.updated_at).not_to be_nil
        end
      end
    end

    context 'draft user stream' do
      let(:row_id) { nil }
      subject { dossier.with_update_stream(dossier.user).champ(type_de_champ_public.public_id(row_id)) }

      it { is_expected.to be_persisted }

      context "in repetition" do
        let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(994) }
        let(:row_id) { row_ids.first }

        it "projects a new record carrying the row_id" do
          expect(subject).to be_new_record
          expect(subject.row_id).to eq(row_id)
        end
      end

      context "missing champ" do
        before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all; dossier.reload }

        it "builds a new champ of the right type" do
          expect(subject).to be_new_record
          expect(subject).to be_a(Champs::TextChamp)
        end

        context "in repetition" do
          let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(994) }
          let(:row_id) { row_ids.first }

          it "builds a new champ carrying the row_id" do
            expect(subject).to be_new_record
            expect(subject).to be_a(Champs::TextChamp)
            expect(subject.row_id).to eq(row_id)
          end
        end
      end
    end
  end

  describe '#public_root_champs' do
    subject { dossier.public_root_champs }

    it "returns the root champs only, without repetition children" do
      expect(subject.map(&:libelle)).to eq(["Un champ text", "Un autre champ text", "Un champ yes no", "Un champ répétable"])
      expect(subject.map(&:libelle)).not_to include('Nom')
    end
  end

  describe '#private_root_champs' do
    subject { dossier.private_root_champs }

    it { expect(subject.map(&:libelle)).to eq(["Une annotation"]) }
  end

  describe '#champs' do
    subject { dossier.champs }

    it "concatenates the public and private champs, repetition children included" do
      expect(subject).to eq(dossier.public_flat_champs + dossier.private_flat_champs)
    end
  end

  describe '#public_flat_champs' do
    subject { dossier.public_flat_champs }

    it "inlines the repetition children after their repetition" do
      expect(subject.map(&:libelle)).to eq(["Un champ text", "Un autre champ text", "Un champ yes no", "Un champ répétable", "Nom"])
    end
  end

  describe '#private_flat_champs' do
    subject { dossier.private_flat_champs }

    it { expect(subject.map(&:libelle)).to eq(["Une annotation"]) }
  end

  describe 'champs laid out as the types de champ are' do
    let(:public_type_de_champs) do
      [
        { libelle: 'a' },
        { type: :header_section, level: 1, libelle: 'h1' },
        { libelle: 'b' },
        { type: :repetition, libelle: 'r', children: [{ libelle: 'r0' }, { type: :header_section, level: 1, libelle: 'rh1' }, { libelle: 'r1' }] },
        { type: :header_section, level: 2, libelle: 'h2' },
        { libelle: 'c' },
      ]
    end
    let(:private_type_de_champs) { [{ libelle: 'd' }] }
    let(:repetition) { dossier.public_flat_champs.find(&:repetition?) }
    let(:rows) { repetition.rows }
    let(:h1) { dossier.public_champs.second }

    # the repetition starts with one row; adding one resets the projected champs,
    # so `repetition` must not be read before
    before { dossier.public_flat_champs.find(&:repetition?).add_row(updated_by: 'test') }

    def libelles(champs) = champs.map(&:libelle)
    def public_ids(champs) = champs.map(&:public_id)
    def champ(libelle, within = h1) = within.flat_children.find { it.libelle == libelle }

    it 'lists the top of the form' do
      expect(libelles(dossier.public_champs)).to eq(['a', 'h1'])
      expect(libelles(dossier.private_champs)).to eq(['d'])
    end

    it 'gives a header section what it holds' do
      expect(libelles(h1.children)).to eq(['b', 'r', 'h2'])
      expect(libelles(champ('h2').children)).to eq(['c'])
      expect(libelles(h1.flat_children)).to eq(['b', 'r', 'r0', 'rh1', 'r1', 'r0', 'rh1', 'r1', 'h2', 'c'])
      expect(public_ids(dossier.public_champs.flat_map { [it, *it.try(:flat_children)] })).to eq(public_ids(dossier.public_flat_champs))
    end

    it 'gives a row what it holds' do
      expect(rows.size).to eq(2)

      rows.each do |row|
        expect(libelles(row.children)).to eq(['r0', 'rh1'])
        expect(libelles(row.flat_children)).to eq(['r0', 'rh1', 'r1'])
        expect(libelles(champ('rh1', row).children)).to eq(['r1'])
        expect(row.flat_children.map(&:row_id)).to all(eq(row.id))
      end
    end

    it 'gives a champ its ancestors' do
      row = rows.second
      r1 = champ('r1', row)

      expect(r1.ancestors).to match([equal(h1), equal(repetition), equal(champ('rh1', row))])
      expect(r1.parent).to equal(champ('rh1', row))
      expect(r1.enclosing_section).to equal(champ('rh1', row))
      expect(r1.enclosing_repetition).to equal(repetition)
      expect(r1).to be_in_repetition.and be_in_section

      r0 = champ('r0', row)
      expect(r0.parent).to equal(repetition)
      expect(r0.enclosing_section).to equal(h1)

      expect(libelles(champ('c').ancestors)).to eq(['h1', 'h2'])
      expect(repetition).to be_in_section
      expect(repetition).not_to be_in_repetition

      a = dossier.public_champs.first
      expect(a.ancestors).to be_empty
      expect(a.parent).to be_nil
      expect(a.enclosing_section).to be_nil
      expect(a.enclosing_repetition).to be_nil
      expect(a).not_to be_in_section
    end

    it 'gives a champ the ancestors of its type de champ' do
      dossier.champs.each do |champ|
        expect(champ.ancestors.map(&:type_de_champ)).to eq(champ.type_de_champ.ancestors)
      end
    end

    it 'numbers the rows from 1, and gives a champ its row' do
      expect(rows.map(&:index)).to eq([1, 2])
      expect(rows.map(&:id)).to eq(repetition.row_ids)
      expect(rows.map(&:repetition)).to all(equal(repetition))
      expect(repetition.rows).to equal(rows)
      expect(dossier.champ_data.find(&:row?).rows).to equal(rows)

      rows.each { |row| expect(row.flat_children.map(&:row)).to all(equal(row)) }
      expect(repetition.row).to be_nil
      expect(dossier.public_champs.first.row).to be_nil
    end

    it 'lays out again once the champs change' do
      r1 = champ('r1', rows.first)
      repetition.add_row(updated_by: 'test')

      expect(dossier.public_flat_champs.find(&:repetition?).rows.size).to eq(3)
      expect(r1.enclosing_repetition.rows.size).to eq(3)
    end

    it 'raises for a champ the dossier did not lay out' do
      champ = create(:type_de_champ_text).build_champ(dossier:)

      expect { champ.ancestors }.to raise_error(ChampLayout::NotLaidOutError)
      expect { champ.row }.to raise_error(ChampLayout::NotLaidOutError)
    end
  end

  describe 'the champ data stored, kept by the layout' do
    let(:layout) { dossier.champ_layout }

    it 'holds the champ data of the revision, and the main stream data outside it, not laid out' do
      outside = dossier.champ_data.create!(type: 'Champs::TextChamp', stable_id: 12345, stream: Dossier::MAIN_STREAM, value: 'outside')
      dossier.reload

      expect(layout.stored_champ_data('12345')).to eq(outside)
      expect(layout.champ('12345')).to be_nil
      expect(layout.stored_champ_data('99')).to equal(layout.champ('99'))
    end

    it 'holds a champ data of another type as stored, the champ projected being of its type de champ' do
      dossier.champ_data.where(stable_id: 992).destroy_all
      dossier.champ_data.create!(type: 'Champs::TextChamp', stable_id: 992, stream: Dossier::MAIN_STREAM, value: 'hello')
      dossier.reload

      expect(layout.stored_champ_data('992')).to have_attributes(class: Champs::TextChamp, value: 'hello')
      expect(layout.champ('992')).to be_a(Champs::YesNoChamp)
    end
  end

  describe '#repetition_add_row' do
    let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
    let(:row_ids) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids }
    subject { dossier.repetition_add_row(type_de_champ_repetition, updated_by: 'test') }

    it do
      expect { subject }.to change { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids.size }.by(1)
      expect(subject).to be_in(row_ids)
    end

    it "raises when the type de champ is not a repetition" do
      expect { dossier.repetition_add_row(dossier.find_type_de_champ_by_stable_id(99), updated_by: 'test') }
        .to raise_error("Can't add row to non-repetition type de champ")
    end
  end

  describe '#repetition_remove_row' do
    let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
    let(:row_id) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids.first }
    let(:row_ids) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids }
    subject { dossier.repetition_remove_row(type_de_champ_repetition, row_id, updated_by: 'test') }

    it { expect { subject }.to change { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids.size }.by(-1) }
    it { row_id; subject; expect(row_id).not_to be_in(row_ids) }

    it "raises when the type de champ is not a repetition" do
      expect { dossier.repetition_remove_row(dossier.find_type_de_champ_by_stable_id(99), row_id, updated_by: 'test') }
        .to raise_error("Can't remove row from non-repetition type de champ")
    end
  end

  describe "#champ_values_for_export" do
    subject { dossier.champ_values_for_export(dossier.revision.public_root_type_de_champs, format: :xlsx) }

    # An empty yes_no exports as "" where the other types export nil.
    it "returns one [libelle, value] pair per root champ" do
      expect(subject).to eq([
        ["Un champ text", nil],
        ["Un autre champ text", nil],
        ["Un champ yes no", ""],
        ["Un champ répétable", nil],
      ])
    end
  end

  describe "#champ_value_for_tag" do
    # only a template naming a champ the dossier revision lacks gets here: surface it
    it "raises for a champ not in the dossier revision" do
      other_revision = create(:procedure, public_type_de_champs: [{ type: :text }, { type: :repetition, children: [{ type: :text }] }]).active_revision
      text, repetition = other_revision.public_type_de_champs

      expect { dossier.champ_value_for_tag(text) }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
      expect { dossier.champ_value_for_tag(repetition) }.to raise_error(DossierChampsConcern::ChampNotInRevisionError)
    end
  end

  describe "#champs_for_prefill" do
    subject { dossier.champs_for_prefill([991, 995]) }

    # Order follows the revision's coordinates, where public and private
    # positions both start at zero: assert on the set, not the sequence.
    it {
      expect(subject.map(&:libelle)).to contain_exactly("Une annotation", "Un autre champ text")
      expect(subject.all?(&:persisted?)).to be_truthy
    }

    it "returns the repetition itself, not its children, and skips children asked for directly" do
      champs = dossier.champs_for_prefill([993, 994])

      expect(champs.map(&:libelle)).to eq(["Un champ répétable"])
    end

    context "missing champ" do
      before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all }

      it {
        expect(subject.map(&:libelle)).to contain_exactly("Une annotation", "Un autre champ text")
        expect(subject.all?(&:persisted?)).to be_truthy
      }
    end
  end

  describe "write guards" do
    let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(99) }
    let(:type_de_champ_private) { dossier.find_type_de_champ_by_stable_id(995) }
    let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
    let(:type_de_champ_repetition_child) { dossier.find_type_de_champ_by_stable_id(994) }

    context "when the dossier is en_construction" do
      let(:dossier) { create(:dossier, :en_construction, procedure:) }

      it "refuses to write a public champ to the main stream" do
        expect { dossier.champ_for_update(type_de_champ_public, updated_by: 'test') }
          .to raise_error('Can not write to "main" stream on a dossier "en construction"')
      end

      it "allows writing a public champ on a buffer stream" do
        expect { dossier.with_update_stream(dossier.user) { dossier.champ_for_update(type_de_champ_public, updated_by: 'test') } }
          .not_to raise_error
      end

      it "refuses to write a private champ to a buffer stream" do
        expect { dossier.with_instructeur_buffer_stream { dossier.champ_for_update(type_de_champ_private, updated_by: 'test') } }
          .to raise_error('Can not write a private champ to "instructeur:buffer" stream')
      end

      it "allows writing a private champ to the main stream" do
        expect { dossier.champ_for_update(type_de_champ_private, updated_by: 'test') }.not_to raise_error
      end
    end

    it "refuses to write a repetition without a row_id" do
      expect { dossier.champ_for_update(type_de_champ_repetition, updated_by: 'test') }
        .to raise_error("type_de_champ 993 in revision #{dossier.revision_id} must have a row_id because it represents a row in a repetition")
    end

    it "refuses to write a repetition child without a row_id" do
      expect { dossier.champ_for_update(type_de_champ_repetition_child, updated_by: 'test') }
        .to raise_error("type_de_champ 994 in revision #{dossier.revision_id} must have a row_id because it is part of a repetition")
    end

    it "refuses to write a row_id on a champ outside any repetition" do
      expect { dossier.champ_for_update(type_de_champ_public, row_id: ULID.generate, updated_by: 'test') }
        .to raise_error("type_de_champ 99 in revision #{dossier.revision_id} can not have a row_id because it is not part of a repetition")
    end
  end

  describe "#champ_for_update" do
    let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
    let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(99) }
    let(:type_de_champ_private) { dossier.find_type_de_champ_by_stable_id(995) }
    let(:row_id) { nil }

    context "public champ" do
      subject { dossier.champ_for_update(type_de_champ_public, row_id:, updated_by: dossier.user.email) }

      it {
        expect(subject.persisted?).to be_truthy
        expect(subject.row_id).to eq(row_id)
      }

      context "in repetition" do
        let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(994) }
        let(:row_id) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids.first }

        it {
          expect(subject.persisted?).to be_truthy
          expect(subject.row_id).to eq(row_id)
        }
      end

      context "missing champ" do
        before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all }

        it {
          expect(subject.persisted?).to be_truthy
          expect(subject.is_a?(Champs::TextChamp)).to be_truthy
        }

        context "in repetition" do
          let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(994) }
          let(:row_id) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids.first }

          it {
            expect(subject.persisted?).to be_truthy
            expect(subject.is_a?(Champs::TextChamp)).to be_truthy
            expect(subject.row_id).to eq(row_id)
          }
        end
      end

      context "champ with type change" do
        let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :text, libelle: "Un champ text", stable_id: 99 }]) }
        let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
        let(:laid_out_champ) { dossier.champ(type_de_champ_public.public_id(nil)) }

        before do
          tdc = dossier.procedure.draft_revision.find_and_ensure_exclusive_use(99)
          tdc.update!(type_champ: TypeDeChamp.type_champs.fetch(:checkbox))
          dossier.procedure.publish_revision!(procedure.administrateurs.first)
          perform_enqueued_jobs
          dossier.reload
        end

        it {
          expect(subject.persisted?).to be_truthy
          expect(subject.is_a?(Champs::CheckboxChamp)).to be_truthy
          expect(subject.value).to be_nil
          expect(laid_out_champ.is_a?(Champs::CheckboxChamp)).to be_truthy
        }

        it "replaces the champ data in the association, the row carried over but its value" do
          previous = dossier.champ_data.find { it.stable_id == 99 && it.main_stream? }
          previous.update_columns(prefilled: true, prefilled_original_value: "on", checkpoint: "history:checkpoint", source_stream: Dossier::USER_BUFFER_STREAM, rebased_at: 1.day.ago, value_updated_at: 2.days.ago)
          carried = previous.reload.attributes.slice("created_at", "prefilled", "prefilled_original_value", "checkpoint", "source_stream", "rebased_at", "value_updated_at")

          champ = subject

          expect(dossier.champ_data).not_to include(previous)
          expect(ChampData.exists?(previous.id)).to be(false)
          expect(dossier.champ_data).to include(champ)
          expect(laid_out_champ).to equal(champ)
          expect(champ).to have_attributes(carried)
          expect(champ.reload).to have_attributes(carried)
        end

        context "when the previous champ had fetched external data" do
          before do
            dossier.champ_data.first.update_columns(external_state: 'fetched', data: { 'title' => 'stale' })
          end

          it "resets the external state along with the data (RAILS-MAN)" do
            expect(subject.idle?).to be(true)
            expect(subject.data).to be_nil
            expect(subject.fetched?).to be(false)
          end
        end
      end

      context "pièce justificative with type change" do
        let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :piece_justificative, libelle: "Un justificatif", stable_id: 99 }]) }
        let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }

        before do
          tdc = dossier.procedure.draft_revision.find_and_ensure_exclusive_use(99)
          tdc.update!(type_champ: TypeDeChamp.type_champs.fetch(:text))
          dossier.procedure.publish_revision!(procedure.administrateurs.first)
          perform_enqueued_jobs
          dossier.reload
        end

        it "leaves the attachments of the previous champ behind" do
          previous = dossier.champ_data.find { it.stable_id == 99 && it.main_stream? }
          expect(previous.piece_justificative_file).to be_attached

          expect(subject).to be_a(Champs::TextChamp)
          expect(subject.piece_justificative_file).not_to be_attached
          expect(ActiveStorage::Attachment.where(record_type: "Champ", record_id: previous.id)).to be_empty
        end
      end

      context "champ on the user buffer with type change" do
        let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :text, libelle: "Un champ text", stable_id: 99 }]) }
        let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }

        before do
          text = dossier.find_type_de_champ_by_stable_id(99)
          dossier.with_update_stream(dossier.user) { dossier.champ_for_update(text, updated_by: dossier.user.email).update!(value: "buffer") }
          tdc = dossier.procedure.draft_revision.find_and_ensure_exclusive_use(99)
          tdc.update!(type_champ: TypeDeChamp.type_champs.fetch(:textarea))
          dossier.procedure.publish_revision!(procedure.administrateurs.first)
          perform_enqueued_jobs
          dossier.reload
          dossier.with_update_stream(dossier.user)
        end

        it "resets the value instead of taking the main stream one" do
          expect(dossier.champ_data.find { it.stable_id == 99 && it.main_stream? }.value).to be_present

          expect(subject).to be_a(Champs::TextareaChamp)
          expect(subject).to have_attributes(stream: Dossier::USER_BUFFER_STREAM, value: nil)
        end
      end

      context "created by another request since the champ data were loaded" do
        let(:dossier) { create(:dossier, :en_construction, procedure:) }

        before do
          dossier.with_update_stream(dossier.user)
          dossier.champ_data.load
          Dossier.find(dossier.id).then do |other|
            other.with_update_stream(other.user) { other.champ_for_update(other.find_type_de_champ_by_stable_id(99), updated_by: other.user.email) }
          end
        end

        it "joins the loaded champ data, laid out as it is returned" do
          champ = subject

          expect(dossier.champ_data).to include(champ)
          expect(dossier.champ(type_de_champ_public.public_id(nil))).to equal(champ)
        end
      end

      # Rows persisted before value normalization moved from before_validation
      # to assignment time (74f2ba6da4) can hold values the current parser
      # rejects; they are never re-normalized on load. The upsert save must
      # self-heal them instead of tripping the iso_8601 validation before the
      # caller has assigned anything (RAILS-MC5).
      [
        { type: :date, legacy_value: '2021-06-31T00:00:00' },
        { type: :datetime, legacy_value: '12/06/2026 à 14h' },
      ].each do |row|
        type, legacy_value = row.values_at(:type, :legacy_value)

        context "#{type} champ with a legacy non-ISO value" do
          let(:public_type_de_champs) { [{ type:, libelle: "Un champ #{type}", stable_id: 99 }] }

          before do
            dossier.champ_for_update(type_de_champ_public, updated_by: dossier.user.email)
            # Raw SQL fragment: a hash through update_all/update_column would
            # run the value normalizer and defeat the simulation.
            dossier.champ_data.where(stable_id: 99).update_all(["value = ?", legacy_value])
            dossier.reload
          end

          it "drops the legacy value and returns the champ" do
            champ = subject
            expect(champ.value).to be_nil
            expect(champ.reload.value).to be_nil
          end
        end
      end

      context "champ carte" do
        let(:public_type_de_champs) { [{ type: :carte, libelle: "Un champ carte", stable_id: 996 }] }
        let(:type_de_champ_public) { dossier.find_type_de_champ_by_stable_id(996) }

        it {
          expect(subject.persisted?).to be_truthy
          expect(subject.is_a?(Champs::CarteChamp)).to be_truthy
          expect(subject.stream).to eq(Dossier::MAIN_STREAM)
          expect(subject.geo_areas.size).to eq(0)
        }

        context 'user:buffer' do
          let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }

          before do
            dossier.with_update_stream(dossier.user)
          end

          let(:main_champ) do
            dossier.with_main_stream do
              dossier.champ(type_de_champ_public.public_id(nil))
            end
          end

          it {
            expect(subject.persisted?).to be_truthy
            expect(subject.is_a?(Champs::CarteChamp)).to be_truthy
            expect(subject.stream).to eq(Dossier::USER_BUFFER_STREAM)
            expect(subject.geo_areas.size).to eq(2)
            expect(subject.geo_areas.size).to eq(main_champ.geo_areas.size)
            expect(subject.geo_areas.first.id).not_to eq(main_champ.geo_areas.first.id)
          }
        end
      end
    end

    context "private champ" do
      subject { dossier.champ_for_update(type_de_champ_private, row_id:, updated_by: dossier.user.email) }

      it {
        expect(subject.persisted?).to be_truthy
        expect(subject.row_id).to eq(row_id)
      }
    end
  end

  describe "#public_champ_for_update" do
    let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
    let(:row_id) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids.first }

    let(:attributes) do
      {
        "99" => { value: "Hello" },
        "991" => { value: "World" },
        "994-#{row_id}" => { value: "Greer" },
      }
    end

    let(:champ_99) { dossier.champ("99") }
    let(:champ_991) { dossier.champ("991") }
    let(:champ_994) { dossier.champ("994-#{row_id}") }

    subject { assign_champs_attributes(attributes) }

    it {
      subject
      expect(dossier.champ_data.any?(&:changed_for_autosave?)).to be_truthy
      expect(champ_99.changed?).to be_truthy
      expect(champ_991.changed?).to be_truthy
      expect(champ_994.changed?).to be_truthy
      expect(champ_99.value).to eq("Hello")
      expect(champ_991.value).to eq("World")
      expect(champ_994.value).to eq("Greer")
      expect(champ_99.source_stream).to be_nil
    }

    context "missing champs" do
      before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all }

      it {
        subject
        expect(dossier.champ_data.any?(&:changed_for_autosave?)).to be_truthy
        expect(champ_99.changed?).to be_truthy
        expect(champ_991.changed?).to be_truthy
        expect(champ_994.changed?).to be_truthy
        expect(champ_99.value).to eq("Hello")
        expect(champ_991.value).to eq("World")
        expect(champ_994.value).to eq("Greer")
      }
    end

    # A published revision changing a champ's type must rewrite the existing
    # champ data: same stable_id, new class, new last_write_type_champ.
    # Each row is (from type, to type, assigned attributes, resulting value).
    [
      { from: :text,     to: :linked_drop_down_list, assign: { primary_value: "primary" }, value: '["primary",""]', to_params: { drop_down_options: ["--primary--", "secondary"] } },
      { from: :textarea, to: :text,                  assign: { value: "test text" },       value: 'test text' },
      { from: :text,     to: :date,                  assign: { value: "2026-08-03" },      value: '2026-08-03' },
      { from: :yes_no,   to: :checkbox,              assign: { value: "true" },            value: 'true' },
      { from: :regions,  to: :text,                  assign: { value: "test text" },       value: 'test text' },
    ].each do |row|
      from, to, assign, value = row.values_at(:from, :to, :assign, :value)
      to_params = row.fetch(:to_params, {})

      context "champ with type change #{from} -> #{to}" do
        let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: from, libelle: "Un champ #{from}", stable_id: 99 }]) }
        let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
        let(:attributes) { { "99" => assign } }

        before do
          tdc = dossier.procedure.draft_revision.find_and_ensure_exclusive_use(99).becomes_type(to)
          tdc.update!(type_champ: TypeDeChamp.type_champs.fetch(to), **to_params)
          dossier.procedure.publish_revision!(procedure.administrateurs.first)
          perform_enqueued_jobs
          dossier.reload
        end

        it "rewrites the champ data as a #{to} champ" do
          expect { subject }.to change { dossier.champ_data.find_by(stable_id: 99).last_write_type_champ }
            .from(TypeDeChamp.type_champs.fetch(from))
            .to(TypeDeChamp.type_champs.fetch(to))
          expect(champ_99).to be_persisted
          expect(champ_99.last_write_type_champ).to eq(TypeDeChamp.type_champs.fetch(to))
          expect(dossier.champ_data.any?(&:changed_for_autosave?)).to be_truthy
          expect(champ_99).to be_changed
          expect(champ_99.value).to eq(value)
        end
      end
    end
  end

  describe "#private_champ_for_update" do
    let(:attributes) do
      {
        "995" => { value: "Hello" },
      }
    end

    let(:annotation_995) { dossier.champ('995') }

    subject { assign_champs_attributes(attributes, scope: :private) }

    it {
      subject
      expect(dossier.champ_data.any?(&:changed_for_autosave?)).to be_truthy
      expect(annotation_995.changed?).to be_truthy
      expect(annotation_995.value).to eq("Hello")
    }

    context "missing champs" do
      before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all }

      it {
        subject
        expect(dossier.champ_data.any?(&:changed_for_autosave?)).to be_truthy
        expect(annotation_995.changed?).to be_truthy
        expect(annotation_995.value).to eq("Hello")
      }
    end
  end

  context 'en_construction(user)' do
    let(:dossier) { create(:dossier, :en_construction, procedure:) }

    describe "#public_champ_for_update" do
      let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
      let(:row_ids) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids }
      let(:row_id) { row_ids.first }

      let(:attributes) do
        {
          "99" => { value: "Hello" },
          "991" => { value: "World" },
          "994-#{row_id}" => { value: "Greer" },
        }
      end

      let(:new_attributes) do
        {
          "99" => { value: "Hello!!!" },
          "994-#{row_id}" => { value: "Greer is the best, for sure !" },
        }
      end

      let(:bad_attributes) do
        {
          "99" => { value: "bad" },
          "994-#{row_id}" => { value: "bad" },
        }
      end

      def main_champ(stable_id, row_id = nil)
        dossier.with_main_stream do
          dossier.champ(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def draft_champ(stable_id, row_id = nil)
        dossier.with_update_stream(dossier.user) do
          dossier.champ(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def main_champ_99 = main_champ(99)
      def main_champ_991 = main_champ(991)
      def main_champ_994 = main_champ(994, row_id)
      def draft_champ_99 = draft_champ(99)
      def draft_champ_991 = draft_champ(991)
      def draft_champ_994 = draft_champ(994, row_id)

      subject do
        dossier.with_update_stream(dossier.user) { assign_champs_attributes(attributes) }
      end

      # Each phase happens at a distinct virtual time on purpose: champ data is
      # deduplicated by taking the most recent updated_at per public_id, and
      # `sort_by` is not stable, so rows sharing an updated_at would resolve
      # arbitrarily. Do not collapse the travel_to blocks.
      it "buffers user edits, merges them into main, and can be reset to the last merge" do
        subject
        dossier.save!

        aggregate_failures "user edits stay on the buffer stream" do
          expect(dossier.user_buffer_changes?).to be_truthy

          expect(main_champ_99.stream).to eq(Dossier::MAIN_STREAM)
          expect(main_champ_991.stream).to eq(Dossier::MAIN_STREAM)
          expect(main_champ_994.stream).to eq(Dossier::MAIN_STREAM)
          expect(main_champ_99.source_stream).to be_nil

          expect(main_champ_99.value).to be_nil
          expect(main_champ_991.value).to be_nil
          expect(main_champ_994.value).to be_nil

          expect(draft_champ_99.stream).to eq(Dossier::USER_BUFFER_STREAM)
          expect(draft_champ_991.stream).to eq(Dossier::USER_BUFFER_STREAM)
          expect(draft_champ_994.stream).to eq(Dossier::USER_BUFFER_STREAM)

          expect(draft_champ_99.value).to eq("Hello")
          expect(draft_champ_991.value).to eq("World")
          expect(draft_champ_994.value).to eq("Greer")
          expect(dossier.history.size).to eq(0)
        end

        dossier.merge_user_buffer_stream!

        aggregate_failures "the first merge promotes the buffer to main" do
          expect(main_champ_99.value).to eq("Hello")
          expect(main_champ_991.value).to eq("World")
          expect(main_champ_994.value).to eq("Greer")
          expect(dossier.history.size).to eq(2)
        end

        travel_to(1.hour.from_now) do
          dossier.with_update_stream(dossier.user) { assign_champs_attributes(new_attributes) }
          dossier.save!
          dossier.merge_user_buffer_stream!
        end

        aggregate_failures "a second merge archives the previous main values" do
          expect(main_champ_99.value).to eq("Hello!!!")
          expect(main_champ_994.value).to eq("Greer is the best, for sure !")
          expect(dossier.history.size).to eq(4)
        end

        travel_to(2.hours.from_now) do
          dossier.with_update_stream(dossier.user) { assign_champs_attributes(bad_attributes) }
          dossier.save!
        end

        aggregate_failures "resetting the buffer restores the last merged values" do
          expect(draft_champ_99.value).to eq("bad")
          expect(draft_champ_991.value).to eq("World")
          expect(draft_champ_994.value).to eq("bad")

          dossier.reset_user_buffer_stream!

          expect(draft_champ_99.value).to eq("Hello!!!")
          expect(draft_champ_991.value).to eq("World")
          expect(draft_champ_994.value).to eq("Greer is the best, for sure !")
        end
      end

      context "missing champs" do
        before { dossier.champ_data.where(type: 'Champs::TextChamp').destroy_all; dossier.champ_data.reload }

        it {
          subject
          dossier.save!

          expect(draft_champ_99.stream).to eq(Dossier::USER_BUFFER_STREAM)
          expect(draft_champ_991.stream).to eq(Dossier::USER_BUFFER_STREAM)
          expect(draft_champ_994.stream).to eq(Dossier::USER_BUFFER_STREAM)

          expect(draft_champ_99.value).to eq("Hello")
          expect(draft_champ_991.value).to eq("World")
          expect(draft_champ_994.value).to eq("Greer")

          expect(dossier.history.size).to eq(0)
          dossier.merge_user_buffer_stream!
          expect(dossier.history.size).to eq(0)
        }
      end

      context "piece_justificative or titre_identite nature" do
        let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }
        let(:public_type_de_champs) do
          [
            { type: :piece_justificative, libelle: "Un champ pj", stable_id: 98 },
            { type: :piece_justificative, nature: 'titre_identite', libelle: "Un champ titre identite", stable_id: 99 },
          ]
        end

        subject do
          dossier.with_update_stream(dossier.user) do
            champ = dossier.public_champ_for_update('98', updated_by: dossier.user.email)
            champ.piece_justificative_file.attach({ io: Rails.root.join('spec/fixtures/files/Contrat.pdf').open, filename: 'Contrat.pdf' })
            champ.save!
            champ = dossier.public_champ_for_update('99', updated_by: dossier.user.email)
            champ.piece_justificative_file.purge
          end
        end

        it {
          subject

          expect(dossier.history.size).to eq(0)
          dossier.merge_user_buffer_stream!
          perform_enqueued_jobs
          dossier.reload
          expect(dossier.history.size).to eq(2)
          dossier.clean_champs_after_instruction!
          dossier.reload

          expect(dossier.history.size).to eq(2)
          expect(dossier.history.map(&:piece_justificative_file).map { [_1.record.type, _1.attached?] }).to match_array([['Champs::PieceJustificativeChamp', true], ['Champs::PieceJustificativeChamp', false]])

          pj_champ = dossier.champ('98')
          expect(pj_champ.piece_justificative_file.size).to eq(2)
          expect(pj_champ.piece_justificative_file.map(&:filename).map(&:to_s)).to eq(['toto.txt', 'Contrat.pdf'])
        }
      end
    end

    describe "#repetition_remove_row" do
      let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }
      let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
      let(:row_ids) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids }
      let(:row_id) { row_ids.first }

      def main_row(stable_id, row_id)
        dossier.with_main_stream do
          dossier.champ_layout.stored_champ_data(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def draft_row(stable_id, row_id)
        dossier.with_update_stream(dossier.user) do
          dossier.champ_layout.stored_champ_data(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def main_champ_993 = main_row(993, row_id)
      def draft_champ_993 = draft_row(993, row_id)

      subject do
        dossier.with_update_stream(dossier.user) { dossier.repetition_remove_row(type_de_champ_repetition, row_id, updated_by: 'test') }
      end

      it {
        expect(main_champ_993.discarded_at).to be_nil
        subject
        expect(main_champ_993.discarded_at).to be_nil
        expect(draft_champ_993.discarded_at).not_to be_nil

        dossier.reload
        dossier.merge_user_buffer_stream!
        dossier.reload

        expect(dossier.history.size).to eq(2)

        dossier.clean_champs_after_submit!
        dossier.reload

        expect(dossier.history.map(&:public_id)).to match_array(["993-#{row_id}", "994-#{row_id}"])
      }
    end

    describe "#reset_user_buffer_stream!" do
      before do
        dossier.with_update_stream(dossier.user) { assign_champs_attributes({ "99" => { value: "Hello" } }) }
        dossier.save!
      end

      it "drops the loaded buffer champ data from the association with their rows" do
        buffer = dossier.champ_data.filter(&:user_buffer_stream?)
        expect(buffer).to be_present

        dossier.reset_user_buffer_stream!

        expect(dossier.champ_data).not_to include(*buffer)
        expect(ChampData.where(id: buffer.map(&:id))).to be_empty
        expect(dossier.user_buffer_changes?).to be(false)
      end

      it "destroys the buffer rows written since the champ data were loaded" do
        dossier.champ_data.load
        Dossier.find(dossier.id).then do |other|
          other.with_update_stream(other.user) { other.public_champ_for_update("991", updated_by: other.user.email).update!(value: "World") }
        end

        dossier.reset_user_buffer_stream!

        expect(dossier.champ_data.where(stream: Dossier::USER_BUFFER_STREAM)).to be_empty
      end
    end

    describe "#merge_user_buffer_stream!" do
      def loaded(stream, public_id) = dossier.champ_data.find { it.stream == stream && it.public_id == public_id }

      before do
        dossier.with_instructeur_buffer_stream { assign_champs_attributes({ "99" => { value: "instructeur" }, "991" => { value: "kept" } }) }
        dossier.with_update_stream(dossier.user) { assign_champs_attributes({ "99" => { value: "usager" } }) }
        dossier.save!
      end

      it "moves the loaded champ data with their rows, leaving nothing for an autosave to write" do
        main = loaded(Dossier::MAIN_STREAM, "99")
        buffer = loaded(Dossier::USER_BUFFER_STREAM, "99")
        main_updated_at = ChampData.find(main.id).updated_at

        checkpoint = dossier.merge_user_buffer_stream!

        expect(main.stream).to eq(checkpoint)
        expect(buffer).to have_attributes(stream: Dossier::MAIN_STREAM, checkpoint:)
        expect(dossier.champ_data.filter(&:changed_for_autosave?)).to be_empty
        expect(ChampData.find(main.id)).to have_attributes(stream: checkpoint, updated_at: main_updated_at)
        expect(ChampData.find(buffer.id)).to have_attributes(stream: Dossier::MAIN_STREAM, checkpoint:)
      end

      it "drops the conflicting instructeur edit from the association with its row" do
        conflicting = loaded(Dossier::INSTRUCTEUR_BUFFER_STREAM, "99")

        dossier.merge_user_buffer_stream!

        expect(dossier.champ_data).not_to include(conflicting)
        expect(ChampData.exists?(conflicting.id)).to be(false)
        expect(dossier.champ_data.filter(&:instructeur_buffer_stream?).map(&:public_id)).to eq(["991"])
      end

      it "drops a conflicting instructeur edit written since the champ data were loaded" do
        conflicting = loaded(Dossier::INSTRUCTEUR_BUFFER_STREAM, "99")
        dossier.champ_data.destroy(conflicting)
        Dossier.find(dossier.id).then do |other|
          other.with_instructeur_buffer_stream { other.public_champ_for_update("99", updated_by: "instructeur").update!(value: "late") }
        end

        dossier.merge_user_buffer_stream!

        expect(ChampData.where(dossier:, stream: Dossier::INSTRUCTEUR_BUFFER_STREAM).map(&:public_id)).to eq(["991"])
      end

      it "leaves a buffer another instance merged as it is" do
        other = Dossier.find(dossier.id).tap { it.champ_data.load }
        dossier.merge_user_buffer_stream!

        expect { expect(other.merge_user_buffer_stream!).to be_nil }
          .not_to change { ChampData.where(dossier:).pluck(:id, :stream, :checkpoint).sort }
      end
    end
  end

  context 'en_construction(instructeur)' do
    let(:dossier) { create(:dossier, procedure:) }

    describe "#public_champ_for_update" do
      let(:type_de_champ_repetition) { dossier.find_type_de_champ_by_stable_id(993) }
      let(:row_ids) { dossier.champ(type_de_champ_repetition.public_id(nil)).row_ids }
      let(:row_id) { row_ids.first }

      let(:user_attributes_0) do
        {
          "99" => { value: "Bonjour" },
          "991" => { value: "Au revoir" },
        }
      end

      let(:attributes_0) do
        {
          "99" => { value: "Hello" },
          "991" => { value: "World" },
          "994-#{row_id}" => { value: "Greer" },
        }
      end

      let(:attributes_1) do
        {
          "99" => { value: "Hello!!!" },
          "994-#{row_id}" => { value: "Greer is the best, for sure !" },
        }
      end

      let(:user_attributes_1) do
        { "99" => { value: "Hello???" } }
      end

      let(:attributes_2) do
        { "99" => { value: "Hello..." } }
      end

      let(:bad_attributes) do
        {
          "99" => { value: "bad" },
          "994-#{row_id}" => { value: "bad" },
        }
      end

      def main_champ(stable_id, row_id = nil)
        dossier.with_main_stream do
          dossier.champ(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def draft_champ(stable_id, row_id = nil)
        dossier.with_instructeur_buffer_stream do
          dossier.champ(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def user_draft_champ(stable_id, row_id = nil)
        dossier.with_update_stream(dossier.user) do
          dossier.champ(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def user_history_champ(stable_id, row_id = nil)
        dossier.with_user_history_stream do
          dossier.champ(TypeDeChamp.public_id(stable_id, row_id))
        end
      end

      def main_champ_99 = main_champ(99)
      def main_champ_991 = main_champ(991)
      def main_champ_994 = main_champ(994, row_id)
      def draft_champ_99 = draft_champ(99)
      def draft_champ_991 = draft_champ(991)
      def draft_champ_994 = draft_champ(994, row_id)
      def user_draft_champ_99 = user_draft_champ(99)
      def user_history_champ_99 = user_history_champ(99)
      def user_history_champ_991 = user_history_champ(991)
      def user_history_champ_994 = user_history_champ(994, row_id)

      subject do
        assign_champs_attributes(user_attributes_0)
        dossier.save!
        dossier.passer_en_construction!
        dossier.with_instructeur_buffer_stream { assign_champs_attributes(attributes_0) }
      end

      # Each phase happens at a distinct virtual time on purpose: champ data is
      # deduplicated by taking the most recent updated_at per public_id, and
      # `sort_by` is not stable, so rows sharing an updated_at would resolve
      # arbitrarily. Do not collapse the travel_to blocks or reuse an offset.
      it "keeps the user and instructeur buffers independent and lets a user merge win" do
        subject
        dossier.save!

        aggregate_failures "instructeur edits stay on their own buffer stream" do
          expect(dossier.instructeur_buffer_changes?).to be_truthy

          expect(main_champ_99.stream).to eq(Dossier::MAIN_STREAM)
          expect(main_champ_991.stream).to eq(Dossier::MAIN_STREAM)
          expect(main_champ_994.stream).to eq(Dossier::MAIN_STREAM)

          expect(main_champ_99.value).to eq('Bonjour')
          expect(main_champ_991.value).to eq('Au revoir')
          expect(main_champ_994.value).to be_nil

          expect(draft_champ_99.stream).to eq(Dossier::INSTRUCTEUR_BUFFER_STREAM)
          expect(draft_champ_991.stream).to eq(Dossier::INSTRUCTEUR_BUFFER_STREAM)
          expect(draft_champ_994.stream).to eq(Dossier::INSTRUCTEUR_BUFFER_STREAM)

          expect(draft_champ_99.value).to eq("Hello")
          expect(draft_champ_991.value).to eq("World")
          expect(draft_champ_994.value).to eq("Greer")
          expect(dossier.history.size).to eq(0)
        end

        dossier.merge_instructeur_buffer_stream!
        dossier.champ_data.reload

        aggregate_failures "merging the instructeur buffer promotes it to main" do
          expect(main_champ_99.value).to eq("Hello")
          expect(main_champ_991.value).to eq("World")
          expect(main_champ_994.value).to eq("Greer")
          expect(dossier.history.size).to eq(2)
        end

        travel_to(10.minutes.from_now) do
          dossier.with_instructeur_buffer_stream { assign_champs_attributes(attributes_1) }
          dossier.save!
        end

        aggregate_failures "new instructeur edits buffer again" do
          expect(draft_champ_99.value).to eq("Hello!!!")
          expect(draft_champ_994.value).to eq("Greer is the best, for sure !")
        end

        travel_to(20.minutes.from_now) do
          dossier.with_update_stream(dossier.user) { assign_champs_attributes(user_attributes_1) }
          dossier.save!

          aggregate_failures "the three streams hold three different values" do
            expect(main_champ_99.value).to eq("Hello")
            expect(draft_champ_99.value).to eq("Hello!!!")
            expect(user_draft_champ_99.value).to eq("Hello???")
          end

          dossier.merge_user_buffer_stream!
          dossier.touch(:en_construction_at)
          dossier.champ_data.reload
        end

        aggregate_failures "a user merge discards the conflicting instructeur edit" do
          expect(draft_champ_99.value).to eq("Hello???")
          expect(main_champ_99.value).to eq("Hello???")
          expect(main_champ_994.value).to eq("Greer")
          expect(dossier.history.size).to eq(3)
        end

        travel_to(30.minutes.from_now) do
          dossier.merge_instructeur_buffer_stream!
          dossier.champ_data.reload
        end

        aggregate_failures "the surviving instructeur edit still merges" do
          expect(main_champ_99.value).to eq("Hello???")
          expect(main_champ_994.value).to eq("Greer is the best, for sure !")
          expect(dossier.history.size).to eq(4)
        end

        travel_to(40.minutes.from_now) do
          dossier.with_instructeur_buffer_stream { assign_champs_attributes(bad_attributes) }
          dossier.save!
        end

        aggregate_failures "resetting the instructeur buffer restores the merged values" do
          expect(draft_champ_99.value).to eq("bad")
          expect(draft_champ_991.value).to eq("World")
          expect(draft_champ_994.value).to eq("bad")

          dossier.reset_instructeur_buffer_stream!

          expect(draft_champ_99.value).to eq("Hello???")
          expect(draft_champ_991.value).to eq("World")
          expect(draft_champ_994.value).to eq("Greer is the best, for sure !")
        end

        travel_to(50.minutes.from_now) do
          dossier.with_instructeur_buffer_stream { assign_champs_attributes(attributes_2) }
          dossier.save!
          dossier.merge_instructeur_buffer_stream!
          dossier.champ_data.reload
        end

        aggregate_failures "main holds the latest values" do
          expect(main_champ_99.value).to eq("Hello...")
          expect(main_champ_991.value).to eq("World")
          expect(main_champ_994.value).to eq("Greer is the best, for sure !")
        end

        aggregate_failures "the user history stream holds the state at last submission" do
          expect(user_history_champ_99.value).to eq("Hello???")
          expect(user_history_champ_991.value).to eq("World")
          expect(user_history_champ_994.value).to eq("Greer")

          expect(user_history_champ_99.source_stream).to eq(Dossier::USER_BUFFER_STREAM)
          expect(user_history_champ_991.source_stream).to eq(Dossier::INSTRUCTEUR_BUFFER_STREAM)
          expect(user_history_champ_994.source_stream).to eq(Dossier::INSTRUCTEUR_BUFFER_STREAM)
        end
      end
    end
  end

  describe 'user history stream' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :text }]) }
    let(:dossier) { create(:dossier, procedure:) }
    let(:type_de_champ) { dossier.revision.public_root_type_de_champs.sole }

    it 'keeps showing a row whose updated_at machinery bumped after the deposit' do
      champ = dossier.champ_for_update(type_de_champ, updated_by: 'usager')
      champ.update!(value: 'before deposit')
      champ.update_timestamps
      dossier.passer_en_construction!

      # an attachment purge, a backfill without no_touching…
      travel_to(1.hour.from_now) { champ.touch }
      dossier.reload

      history_champ = dossier.with_user_history_stream { dossier.champ(type_de_champ.public_id(nil)) }

      expect(history_champ).to be_persisted
      expect(history_champ.value).to eq('before deposit')
    end
  end

  describe '#set_default_value_for_france_connect_champs' do
    let!(:procedure) { create(:procedure, :published, :with_api_particulier_token, public_type_de_champs:, for_individual: true) }
    let(:public_type_de_champs) { [{ type: :quotient_familial }] }
    # Memoized before any context publishes a second quotient_familial tdc.
    let(:qf_stable_id) { procedure.published_revision.type_de_champs.sole.stable_id }
    # Enumerable#find over the loaded association, not find_by: the examples
    # stub this instance, so it has to be the same object the concern reuses.
    let(:champ_qf) { dossier.champ_data.find { it.stable_id == qf_stable_id } }
    let!(:fci) { create(:france_connect_information, user: dossier.user) }

    # The champs are instantiated inside the method under test, so there is no
    # instance to stub up front; collect them as they ask to be fetched.
    let(:fetched_instances) { [] }
    let(:old_qf) { dossier.public_root_champs.find { it.stable_id == qf_stable_id } }
    let(:new_qf) { dossier.public_root_champs.find { it.stable_id != qf_stable_id } }

    def stub_fetch_later(collector)
      allow_any_instance_of(Champs::QuotientFamilialChamp)
        .to receive(:fetch_later!) do |instance|
          collector << instance
          nil
        end
    end

    def add_second_quotient_familial_tdc
      procedure.draft_revision.add_type_de_champ({
        type_champ: TypeDeChamp.type_champs.fetch(:quotient_familial),
        libelle: "QF 2",
      })
      procedure.publish_revision!(procedure.administrateurs.first)
      dossier.reload
      dossier.rebase!
    end

    context 'when dossier is in a brouillon' do
      let(:dossier) { create(:dossier, :brouillon, procedure:, for_procedure_preview: false, for_tiers: false) }

      subject { dossier.set_default_value_for_france_connect_champs(dossier.user.email) }

      context 'when the user starts a new dossier' do
        before { allow(champ_qf).to receive(:fetch_later!).and_return(nil) }

        it 'set a default value for the quotient_familial champ' do
          subject
          expect(champ_qf).to have_received(:fetch_later!)
        end
      end

      context "when the champ was attempted to be fetched, and later the user returns to their dossier" do
        before do
          champ_qf.update(external_state: 'fetched')
          dossier.reload
          allow(champ_qf).to receive(:fetch_later!).and_return(nil)
        end

        it 'does not attempt to fetch the champ again' do
          subject
          expect(champ_qf).not_to have_received(:fetch_later!)
        end
      end

      context 'when the admin add a new quotient_familial tdc' do
        before do
          champ_qf.update(external_state: 'fetched')
          add_second_quotient_familial_tdc
          stub_fetch_later(fetched_instances)
        end

        it 'does not attempt to fetch the old champ again, but does attempt to set the new champ' do
          subject

          expect(fetched_instances.map(&:stable_id)).to contain_exactly(new_qf.stable_id)
        end
      end
    end

    context 'when the dossier is in en_construction' do
      let(:dossier) { create(:dossier, :en_construction, procedure:, for_procedure_preview: false, for_tiers: false) }

      subject { dossier.with_update_stream(dossier.user).set_default_value_for_france_connect_champs(dossier.user.email) }

      context 'when the user wants to modify their dossier' do
        before do
          allow(champ_qf).to receive(:may_fetch_later!).and_return(nil)
        end

        it 'does not set a default champ on user_buffer, and does not attempt to fetch the main_stream_champ again' do
          subject
          expect(champ_qf).not_to have_received(:may_fetch_later!)
          expect(dossier.send(:champ_data_on_user_buffer_stream)).to be_empty
        end
      end

      context 'when the admin add a new quotient_familial tdc' do
        before do
          champ_qf.update(external_state: 'idle')
          add_second_quotient_familial_tdc
          stub_fetch_later(fetched_instances)
        end

        it 'does not attempt to fetch the old champ again, but does attempt to set the new champ on user_buffer_stream' do
          subject

          expect(fetched_instances.map(&:stable_id)).to contain_exactly(new_qf.stable_id)

          buffered = dossier.send(:champ_data_on_user_buffer_stream)
          expect(buffered.map(&:stable_id)).to contain_exactly(new_qf.stable_id)
        end
      end
    end
  end

  describe "#user_changed_columns" do
    let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }

    context "when the user buffer stream is empty" do
      it { expect(dossier.user_changed_columns).to eq([]) }
    end

    context "when the user buffer stream has pending changes" do
      before do
        dossier.with_update_stream(dossier.user) do
          dossier.public_champ_for_update('99', updated_by: dossier.user.email)
            .assign_attributes(value: "Nouvelle valeur")
        end
        dossier.save!
      end

      it "returns the changed column with its new buffer value" do
        columns = dossier.user_changed_columns

        expect(columns.map(&:stable_id)).to contain_exactly(99)
        expect(columns.first.label).to eq("Un champ text")
        expect(columns.first.value).to eq("Nouvelle valeur")
      end

      it "ignores columns whose value did not change" do
        expect(dossier.user_changed_columns.map(&:stable_id)).not_to include(991)
      end
    end

    context "when the user buffer stream changes a champ inside a repetition" do
      let(:row_id) do
        type_de_champ = dossier.find_type_de_champ_by_stable_id(993)
        dossier.champ(type_de_champ.public_id(nil)).row_ids.first
      end

      before do
        dossier.with_update_stream(dossier.user) do
          dossier.public_champ_for_update("994-#{row_id}", updated_by: dossier.user.email)
            .assign_attributes(value: "Valeur dans la répétition")
        end
        dossier.save!
      end

      it "returns the changed column for the repetition child" do
        columns = dossier.user_changed_columns

        column = columns.find { _1.stable_id == 994 }
        expect(column).not_to be_nil
        expect(column.value).to eq("Valeur dans la répétition")
      end
    end

    context "when the user buffer stream adds geometry to a carte (geojson) champ" do
      let(:public_type_de_champs) { [{ type: :carte, libelle: "Une carte", stable_id: 996 }] }
      let(:dossier) { create(:dossier, :en_construction, procedure:) }
      let(:geo_area) { build(:geo_area, :selection_utilisateur, :polygon) }

      before do
        dossier.with_update_stream(dossier.user) do
          champ = dossier.public_champ_for_update('996', updated_by: dossier.user.email)
          champ.update(geo_areas: [geo_area])
        end
        dossier.save!
      end

      it "returns the geojson changed column with its feature collection" do
        columns = dossier.user_changed_columns

        column = columns.find { _1.stable_id == 996 }
        expect(column).not_to be_nil
        expect(column.type).to eq(:geojson)

        feature_collection = column.value
        expect(feature_collection[:type]).to eq('FeatureCollection')
        expect(feature_collection[:features].size).to eq(1)
      end
    end

    context "when the user buffer stream attaches a file to a piece justificative (attachments) champ" do
      let(:public_type_de_champs) { [{ type: :piece_justificative, libelle: "Une pièce", stable_id: 997 }] }
      let(:dossier) { create(:dossier, :en_construction, procedure:) }

      before do
        dossier.with_update_stream(dossier.user) do
          champ = dossier.public_champ_for_update('997', updated_by: dossier.user.email)
          champ.piece_justificative_file.attach(io: Rails.root.join('spec/fixtures/files/Contrat.pdf').open, filename: 'Contrat.pdf')
          champ.save!
        end
        dossier.save!
      end

      it "returns the attachments changed column with the attached file" do
        columns = dossier.user_changed_columns

        column = columns.find { _1.stable_id == 997 }
        expect(column).not_to be_nil
        expect(column.type).to eq(:attachments)
        expect(column.value.map { _1.filename.to_s }).to eq(['Contrat.pdf'])
      end
    end
  end

  describe "#instructeur_changed_columns" do
    let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }

    context "when the instructeur buffer stream is empty" do
      it { expect(dossier.instructeur_changed_columns).to eq([]) }
    end

    context "when the instructeur buffer stream has pending changes" do
      before do
        dossier.with_instructeur_buffer_stream do
          dossier.public_champ_for_update('99', updated_by: 'instructeur@exemple.fr')
            .assign_attributes(value: "Correction instructeur")
        end
        dossier.save!
      end

      it "returns the changed column with its new buffer value" do
        columns = dossier.instructeur_changed_columns

        expect(columns.map(&:stable_id)).to contain_exactly(99)
        expect(columns.first.label).to eq("Un champ text")
        expect(columns.first.value).to eq("Correction instructeur")
      end

      it "does not report changes on the user buffer stream" do
        expect(dossier.user_changed_columns).to eq([])
      end
    end

    context "when the instructeur buffer stream attaches a file to a piece justificative (attachments) champ" do
      let(:public_type_de_champs) { [{ type: :piece_justificative, libelle: "Une pièce", stable_id: 997 }] }
      let(:dossier) { create(:dossier, :en_construction, procedure:) }

      before do
        dossier.with_instructeur_buffer_stream do
          champ = dossier.public_champ_for_update('997', updated_by: 'instructeur@exemple.fr')
          champ.piece_justificative_file.attach(io: Rails.root.join('spec/fixtures/files/Contrat.pdf').open, filename: 'Contrat.pdf')
          champ.save!
        end
        dossier.save!
      end

      it "returns the attachments changed column with the attached file" do
        columns = dossier.instructeur_changed_columns

        column = columns.find { _1.stable_id == 997 }
        expect(column).not_to be_nil
        expect(column.type).to eq(:attachments)
        expect(column.value.map { _1.filename.to_s }).to eq(['Contrat.pdf'])
      end
    end

    context "when the instructeur buffer stream changes a champ inside a repetition" do
      let(:row_id) do
        type_de_champ = dossier.find_type_de_champ_by_stable_id(993)
        dossier.champ(type_de_champ.public_id(nil)).row_ids.first
      end

      before do
        dossier.with_instructeur_buffer_stream do
          dossier.public_champ_for_update("994-#{row_id}", updated_by: 'instructeur@exemple.fr')
            .assign_attributes(value: "Correction dans la répétition")
        end
        dossier.save!
      end

      it "returns the changed column for the repetition child" do
        column = dossier.instructeur_changed_columns.find { _1.stable_id == 994 }

        expect(column).not_to be_nil
        expect(column.value).to eq("Correction dans la répétition")
      end
    end

    context "when the instructeur buffer stream removes a repetition row" do
      let(:type_de_champ) { dossier.find_type_de_champ_by_stable_id(993) }
      let(:row_id) { dossier.champ(type_de_champ.public_id(nil)).row_ids.first }

      def remove_row
        dossier.with_instructeur_buffer_stream do
          dossier.repetition_remove_row(type_de_champ, row_id, updated_by: 'instructeur@exemple.fr')
        end
        dossier.save!
      end

      it "reports the removed row champs with their previous value" do
        remove_row
        column = dossier.instructeur_changed_columns.find { _1.stable_id == 994 }

        expect(column).not_to be_nil
        expect(column.value).to be_nil
        expect(column.previous_value).to be_present
      end

      it "still reports the row champs as removed after editing a champ of the row" do
        dossier.with_instructeur_buffer_stream do
          dossier.public_champ_for_update("994-#{row_id}", updated_by: 'instructeur@exemple.fr')
            .assign_attributes(value: "Modifié puis supprimé")
        end
        dossier.save!
        remove_row
        column = dossier.instructeur_changed_columns.find { _1.stable_id == 994 }

        expect(column.value).to be_nil
        expect(column.previous_value).not_to eq("Modifié puis supprimé")
      end

      it "refuses to edit a champ of the removed row" do
        remove_row

        expect { dossier.with_instructeur_buffer_stream { dossier.public_champ_for_update("994-#{row_id}", updated_by: 'instructeur@exemple.fr') } }
          .to raise_error(DossierChampsConcern::ChampNotInRevisionError)
      end
    end
  end

  describe "#reload" do
    it "drops the memoized champs so a concurrent write is picked up" do
      expect(dossier.public_root_champs.size).to eq(4)

      dossier.champ_data.where(stable_id: 99).destroy_all
      # still memoized
      expect(dossier.public_root_champs.find { _1.stable_id == 99 }).to be_persisted

      dossier.reload

      expect(dossier.public_root_champs.find { _1.stable_id == 99 }).to be_new_record
    end
  end

  describe "#merge_user_buffer_stream!" do
    let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }

    it "returns nil and archives nothing when the buffer is empty" do
      expect { expect(dossier.merge_user_buffer_stream!).to be_nil }
        .not_to change { dossier.history.size }
    end

    it "returns the history stream the previous main values were moved to" do
      dossier.with_update_stream(dossier.user) do
        dossier.public_champ_for_update('99', updated_by: dossier.user.email).assign_attributes(value: "Nouvelle valeur")
      end
      dossier.save!

      history_stream = dossier.merge_user_buffer_stream!

      expect(history_stream).to start_with(Dossier::HISTORY_STREAM)
      expect(dossier.history.map(&:stream)).to all(eq(history_stream))
      expect(dossier.champ_data.find { _1.stable_id == 99 && _1.main_stream? }.checkpoint).to eq(history_stream)
    end

    it "stamps value_updated_at on merged champs" do
      dossier.with_update_stream(dossier.user) do
        dossier.public_champ_for_update('99', updated_by: dossier.user.email).assign_attributes(value: "Nouvelle valeur")
      end
      dossier.save!

      dossier.merge_user_buffer_stream!

      merged = dossier.champ_data.find { _1.stable_id == 99 && _1.main_stream? }.reload
      expect(merged.read_attribute(:value_updated_at)).to eq(merged.updated_at)
      expect(merged.read_attribute(:value_updated_at)).to be_present
    end
  end

  # Housekeeping run by the state transitions: #clean_champs_after_submit! on
  # dépôt and on each usager correction, #clean_champs_after_instruction! on
  # each decision. One example per rule, then one per entry point.
  describe 'champ cleanup on transitions' do
    include Logic

    let(:hidden) { ds_eq(constant(true), constant(false)) }
    let(:public_type_de_champs) do
      [
        { type: :text, stable_id: 90 },
        { type: :text, stable_id: 91 },
        { type: :piece_justificative, stable_id: 92, condition: hidden },
        { type: :repetition, stable_id: 94, children: [{ type: :text, stable_id: 941 }] },
        { type: :repetition, stable_id: 95, children: [{ type: :text, stable_id: 951 }] },
        { type: :repetition, stable_id: 96, children: [{ type: :text, stable_id: 961 }], condition: hidden },
        { type: :text, stable_id: 97, condition: hidden },
        { type: :piece_justificative, nature: 'titre_identite', stable_id: 98 },
        { type: :piece_justificative, pj_auto_purge: '1', stable_id: 99 },
        { type: :piece_justificative, stable_id: 100 },
      ]
    end
    let(:procedure) { create(:procedure, :published, :for_individual, public_type_de_champs:) }
    let(:dossier) { create(:dossier, :en_construction, :with_individual, :with_populated_champs, procedure:) }
    let(:file) { fixture_file_upload('spec/fixtures/files/logo_test_procedure.png', 'image/png') }

    before { allow(ClamavService).to receive(:safe_file?).and_return(true) }

    def main_champs(stable_id) = dossier.champ_data.where(stable_id:, stream: Dossier::MAIN_STREAM)
    def rows_of(stable_id) = dossier.champ_data.filter { it.row? && it.stable_id == stable_id }
    def attach_pj(stable_id) = main_champs(stable_id).sole.piece_justificative_file.attach(file)

    # After a revision changed the type of the champ, the champ_data row keeps
    # its piece_justificative STI type while the type de champ is now an IBAN.
    def retype_to_iban(stable_id)
      procedure.draft_revision.find_and_ensure_exclusive_use(stable_id)
        .becomes_type(:iban)
        .update!(type_champ: TypeDeChamp.type_champs.fetch(:iban))
      publish_and_rebase
      expect(dossier.champ_data.find_by(stable_id:)).to be_a(Champs::PieceJustificativeChamp)
    end

    def remove_from_revision(stable_id)
      procedure.draft_revision.remove_type_de_champ(stable_id)
      publish_and_rebase
    end

    def publish_and_rebase
      procedure.publish_revision!(procedure.administrateurs.first)
      perform_enqueued_jobs
      dossier.reload
    end

    describe '#clean_champs_after_submit!' do
      subject(:clean) do
        dossier.reload.clean_champs_after_submit!
        dossier.reload
      end

      # The rebase normally drops them; this guards the dossiers that were
      # submitted before the rebase caught up.
      it 'removes the champs whose type de champ is no longer in the revision' do
        orphan = main_champs(90).sole.dup
        orphan.stable_id = 12_345
        orphan.save!(validate: false)
        expect(main_champs(12_345)).to be_present

        clean

        expect(main_champs(12_345)).to be_empty
        expect(main_champs(90)).to be_present
      end

      it 'removes the discarded repetition rows' do
        rows_of(94).first.touch(:discarded_at)
        row_count = rows_of(94).size

        clean

        expect(rows_of(94).size).to eq(row_count - 1)
        expect(rows_of(94).none?(&:discarded?)).to be(true)
      end

      it 'removes the rows of hidden repetitions and keeps the visible ones' do
        expect(rows_of(96)).to be_present

        clean

        expect(rows_of(96)).to be_empty
        expect(rows_of(95)).to be_present
      end

      it 'clears the values of hidden champs and keeps the visible ones' do
        expect(main_champs(97).sole.value).to be_present
        attach_pj(92)

        clean

        expect(main_champs(97).sole.value).to be_nil
        expect(main_champs(92).sole.piece_justificative_file).not_to be_attached
        expect(main_champs(90).sole.value).to be_present
      end

      it 'keeps the attachments of visible pièces justificatives, whatever their nature' do
        [98, 99, 100].each { attach_pj(it) }

        clean

        expect([98, 99, 100].map { main_champs(it).sole.piece_justificative_file.attached? }).to all(be(true))
      end

      # The projection of the retyped row is a fresh, blank IBAN champ: the
      # persisted row behind it is the one to wipe.
      it 'purges the attachments of a pièce justificative whose type de champ changed type' do
        attach_pj(100)
        retype_to_iban(100)

        clean

        expect(main_champs(100).sole.piece_justificative_file).not_to be_attached
      end

      context 'with a hidden pre_rempli champ' do
        let(:public_type_de_champs) { [{ type: :pre_rempli, pre_rempli_hidden: '1', stable_id: 101 }] }

        it 'preserves its value' do
          main_champs(101).sole.update!(value: 'valeur cachée')
          clean
          expect(main_champs(101).sole.value).to eq('valeur cachée')
        end
      end

      context 'with a pre_rempli champ behind a false condition' do
        let(:public_type_de_champs) { [{ type: :pre_rempli, stable_id: 101, condition: hidden }] }

        it 'clears its value like any hidden champ' do
          main_champs(101).sole.update!(value: 'valeur conditionnelle')
          clean
          expect(main_champs(101).sole.value).to be_nil
        end
      end

      describe 'pièce justificative of a FranceConnect champ' do
        let(:public_type_de_champs) { [{ type: :quotient_familial, stable_id: 102 }] }
        let(:champ) { main_champs(102).sole }

        before { champ.piece_justificative_file.attach(file) }

        it 'is purged when the fetched data were confirmed accurate' do
          champ.update!(value: 'true', external_state: 'fetched')
          clean
          expect(champ.reload.piece_justificative_file).not_to be_attached
        end

        it 'is kept when the fetched data were not confirmed' do
          champ.update!(value: 'false', external_state: 'fetched')
          clean
          expect(champ.reload.piece_justificative_file).to be_attached
        end

        it 'is kept when nothing was fetched' do
          champ.update!(external_state: 'idle')
          clean
          expect(champ.reload.piece_justificative_file).to be_attached
        end
      end
    end

    describe '#clean_champs_after_instruction!' do
      let(:dossier) { create(:dossier, :en_instruction, :with_individual, :with_populated_champs, procedure:) }

      subject(:clean) do
        dossier.reload.clean_champs_after_instruction!
        dossier.reload
      end

      before { [98, 99, 100].each { attach_pj(it) } }

      it 'purges titres identité and auto-purged pièces justificatives, keeps the others' do
        clean

        expect(main_champs(98).sole.piece_justificative_file).not_to be_attached
        expect(main_champs(99).sole.piece_justificative_file).not_to be_attached
        expect(main_champs(100).sole.piece_justificative_file).to be_attached
      end

      it 'removes the discarded repetition rows but keeps the hidden champs' do
        rows_of(94).first.touch(:discarded_at)
        row_count = rows_of(94).size

        clean

        expect(rows_of(94).size).to eq(row_count - 1)
        expect(main_champs(97).sole.value).to be_present
        expect(rows_of(96)).to be_present
      end

      it 'purges the titres identité on every stream, history included' do
        dossier.with_update_stream(dossier.user) do
          dossier.public_champ_for_update('98', updated_by: dossier.user.email).piece_justificative_file.attach(file)
        end
        dossier.merge_user_buffer_stream!
        expect(dossier.history.filter { it.stable_id == 98 }.map(&:piece_justificative_file)).to all(be_attached)

        clean

        expect(dossier.history.filter { it.stable_id == 98 }.map(&:piece_justificative_file)).to all(satisfy { !it.attached? })
        expect(main_champs(98).sole.piece_justificative_file).not_to be_attached
      end

      # Nothing can display a pièce justificative whose type de champ changed type
      # (RAILS-MH0) or left the revision: its attachments are stale whatever its
      # nature, and a former titre identité among them must not survive.
      it 'purges a pièce justificative whose type de champ changed type, whatever its nature' do
        retype_to_iban(98)
        retype_to_iban(100)

        clean

        expect(dossier.champ_data.find_by(stable_id: 98).piece_justificative_file).not_to be_attached
        expect(dossier.champ_data.find_by(stable_id: 100).piece_justificative_file).not_to be_attached
      end

      it 'purges a pièce justificative whose type de champ left the revision, whatever its nature' do
        remove_from_revision(98)
        remove_from_revision(100)

        clean

        expect(dossier.champ_data.find_by(stable_id: 98).piece_justificative_file).not_to be_attached
        expect(dossier.champ_data.find_by(stable_id: 100).piece_justificative_file).not_to be_attached
      end
    end

    describe 'entry points' do
      it 'cleans on dépôt' do
        dossier = create(:dossier, :brouillon, :with_individual, :with_populated_champs, procedure:)

        dossier.passer_en_construction!

        expect(dossier.reload.champ_data.find_by(stable_id: 97).value).to be_nil
      end

      it 'cleans on each usager correction' do
        main_champs(97).sole.update_columns(value: 'réapparu')

        dossier.usager_submit_en_construction!

        expect(main_champs(97).sole.value).to be_nil
      end

      it 'does not clean on an instructeur correction' do
        instructeur = create(:instructeur)
        procedure.defaut_groupe_instructeur.add_instructeurs(ids: [instructeur.id])
        main_champs(97).sole.update_columns(value: 'réapparu')

        dossier.instructeur_submit_en_construction!(instructeur:)

        expect(main_champs(97).sole.value).to eq('réapparu')
      end

      it 'purges the titres identité on decision' do
        dossier = create(:dossier, :en_instruction, :with_individual, :with_populated_champs, procedure:)
        champ = dossier.champ_data.find_by(stable_id: 98)
        champ.piece_justificative_file.attach(file)

        dossier.accepter!(instructeur: create(:instructeur), motivation: 'ok')

        expect(champ.reload.piece_justificative_file).not_to be_attached
      end
    end
  end
end
