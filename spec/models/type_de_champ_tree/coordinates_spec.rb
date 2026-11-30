# frozen_string_literal: true

# While a deployment rolls, the code before the tree editor still runs, and
# rebuilds the tree of a draft from its coordinates at each of its edits: every
# tree written has to read back from them.
describe TypeDeChampTree::Coordinates do
  let(:procedure) do
    create(:procedure, :published,
      public_type_de_champs: [
        { type: :header_section, level: 1, libelle: 'h1' },
        { libelle: 'a' },
        { type: :header_section, level: 2, libelle: 'h2' },
        { libelle: 'b' },
        { type: :repetition, libelle: 'r', children: [{ libelle: 'r1' }, { libelle: 'r2' }] },
        { type: :header_section, level: 1, libelle: 'h1 bis' },
        { libelle: 'c' },
      ],
      private_type_de_champs: [{ libelle: 'p' }])
  end
  let(:draft) { procedure.draft_revision }

  def coordinates(revision) = ProcedureRevisionTypeDeChamp.where(revision_id: revision.id).includes(:type_de_champ).to_a
  def stored_tree(revision) = ProcedureRevision.find(revision.id).type_de_champ_tree

  def expect_coordinates_to_follow_the_tree(revision)
    tree = stored_tree(revision)

    expect(TypeDeChampTree.from_coordinates(coordinates(revision))).to eq(tree)
    expect(coordinates(revision).size).to eq(tree.nodes.size)
  end

  def stable_id(libelle) = draft.type_de_champs.find { it.libelle == libelle }.stable_id

  it 'follow every edit of the draft' do
    added = draft.add_type_de_champ(type_champ: :text, libelle: 'd', after_stable_id: stable_id('a'))
    expect_coordinates_to_follow_the_tree(draft)

    draft.add_type_de_champ(type_champ: :text, libelle: 'r3', parent_stable_id: stable_id('r'), after_stable_id: stable_id('r1'))
    expect_coordinates_to_follow_the_tree(draft)

    draft.move_type_de_champ(added.stable_id, 5)
    expect_coordinates_to_follow_the_tree(draft)

    header_section = draft.find_and_ensure_exclusive_use(added.stable_id).becomes_type('header_section')
    draft.update_type_de_champ(header_section, type_champ: 'header_section', header_section_level: '2')
    expect_coordinates_to_follow_the_tree(draft)

    draft.remove_type_de_champ(stable_id('h2'))
    expect_coordinates_to_follow_the_tree(draft)
  end

  it 'follow the copy an edit makes of a published type de champ' do
    published = draft.type_de_champ(stable_id('r1'))

    draft.update_type_de_champ(draft.find_and_ensure_exclusive_use(published.stable_id), libelle: 'r1 bis')

    expect(draft.type_de_champ(published.stable_id).id).not_to eq(published.id)
    expect_coordinates_to_follow_the_tree(draft)
  end

  it 'are written for the draft a publication makes' do
    draft.add_type_de_champ(type_champ: :text, libelle: 'd', after_stable_id: stable_id('a'))

    procedure.publish_revision!(procedure.administrateurs.first)

    expect_coordinates_to_follow_the_tree(procedure.published_revision)
    expect_coordinates_to_follow_the_tree(procedure.reload.draft_revision)
  end

  it 'are written for the draft of a clone' do
    clone = procedure.clone(admin: procedure.administrateurs.first)

    expect_coordinates_to_follow_the_tree(clone.draft_revision)
  end
end
