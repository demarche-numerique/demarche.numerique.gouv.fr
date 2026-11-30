# frozen_string_literal: true

# FIXME: where a type de champ sat in a revision, before the revisions stored
# their tree (ProcedureRevision#type_de_champ_tree). Written along the tree
# for the code before the tree editor, which reads them while a deployment
# rolls (TypeDeChampTree::Coordinates), until the table is dropped (#14009).
class ProcedureRevisionTypeDeChamp < ApplicationRecord
  belongs_to :revision, class_name: 'ProcedureRevision'
  belongs_to :type_de_champ

  belongs_to :parent, class_name: 'ProcedureRevisionTypeDeChamp', optional: true
  has_many :children_revision_type_de_champs, foreign_key: :parent_id, class_name: 'ProcedureRevisionTypeDeChamp', inverse_of: :parent, dependent: :destroy

  delegate :type_champ, :repetition?, :public?, to: :type_de_champ

  def stable_id
    @stable_id ||= type_de_champ.stable_id
  end

  def root?
    persisted? ? parent_id.nil? : parent.nil?
  end
end
