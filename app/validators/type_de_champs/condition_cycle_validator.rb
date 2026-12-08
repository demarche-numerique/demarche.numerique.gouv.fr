# frozen_string_literal: true

# Un champ public conditionné sur une annotation (#14251) rend constructible un cycle
# public ↔ privé, invisible pour ConditionValidator qui ne voit qu'une collection à la fois.
# Rien de ce que tient un cycle ne s'affiche (Champ#visible?).
class TypeDeChamps::ConditionCycleValidator < ActiveModel::EachValidator
  def self.libelles(cycle_tdcs) = [*cycle_tdcs, cycle_tdcs.first].map { it.libelle.truncate(50) }.join(' → ')

  def validate_each(procedure, attribute, tdcs)
    cycle_tdcs = cycle(tdcs, section_conditions: procedure.section_conditions_enabled?)
    return if cycle_tdcs.nil?

    procedure.errors.add(attribute, :condition_cycle, type_de_champ: cycle_tdcs.first, libelles: self.class.libelles(cycle_tdcs))
  end

  # Les types de champ d'une boucle, nil s'il n'y en a pas. section_conditions : la condition
  # d'un titre de section vaut pour toute sa section (Procedure#section_conditions_enabled).
  def cycle(tdcs, section_conditions:)
    tdcs_by_stable_id = tdcs.index_by(&:stable_id)
    edges = tdcs.to_h do |tdc|
      sources = tdc.condition? ? tdc.condition.sources.filter { visible_from?(tdcs_by_stable_id[it], tdc) } : []
      [tdc.stable_id, [*sources, *hiders(tdc, section_conditions).map(&:stable_id)]]
    end
    cycle = find_cycle(edges)

    tdcs_by_stable_id.values_at(*cycle) if cycle
  end

  private

  # Comme Champ#visible? : un champ hors répétition ne voit que les champs hors répétition,
  # un enfant y ajoute sa ligne.
  def visible_from?(source, tdc)
    return false if source.nil?
    return true if !source.in_repetition?

    source.enclosing_repetition.stable_id == tdc.enclosing_repetition&.stable_id
  end

  # Comme Champ#visible? : ce qui contient un champ le masque avec lui, sa répétition et,
  # si la condition d'un titre de section vaut pour toute sa section, ce titre et ceux qui
  # le remplacent (TypeDeChamp#alternate_headings).
  def hiders(tdc, section_conditions)
    parent = section_conditions ? tdc.parent : tdc.enclosing_repetition
    parent ? [parent, *parent.alternate_headings] : []
  end

  def find_cycle(edges)
    visited = Set.new

    edges.each_key do |stable_id|
      cycle = walk(stable_id, edges, [], visited)
      return cycle if cycle
    end

    nil
  end

  # `path` est la pile courante : retomber sur un stable_id qui y figure déjà est une arête
  # arrière, et `path[index..]` en est exactement la boucle.
  def walk(stable_id, edges, path, visited)
    index = path.index(stable_id)
    return path[index..] if index
    return nil if visited.include?(stable_id)

    path.push(stable_id)

    edges.fetch(stable_id, []).each do |source_id|
      cycle = walk(source_id, edges, path, visited)
      return cycle if cycle
    end

    path.pop
    visited << stable_id
    nil
  end
end
