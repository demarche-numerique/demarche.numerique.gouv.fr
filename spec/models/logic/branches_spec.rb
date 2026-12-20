# frozen_string_literal: true

describe Logic::Branches do
  include Logic

  let(:yes_no) { build(:type_de_champ_yes_no, stable_id: 1, mandatory: true) }
  let(:number) { build(:type_de_champ_integer_number, stable_id: 2, mandatory: false) }
  let(:if_yes) { build(:type_de_champ_text, stable_id: 3, condition: ds_eq(champ_value(1), constant(true))) }
  let(:if_no) { build(:type_de_champ_text, stable_id: 4, condition: ds_eq(champ_value(1), constant(false))) }
  let(:if_adult) { build(:type_de_champ_text, stable_id: 5, condition: greater_than_eq(champ_value(2), constant(18))) }
  let(:plain) { build(:type_de_champ_text, stable_id: 6) }

  subject(:clusters) { described_class.new(type_de_champs).clusters }

  def visible_sets(cluster) = cluster.branches.map { it.visible.to_a.sort }

  def sources(cluster) = cluster.sources.map(&:type_de_champ)

  context 'without conditions' do
    let(:type_de_champs) { [yes_no, plain] }

    it { is_expected.to be_empty }
  end

  context 'with a mandatory yes/no source' do
    let(:type_de_champs) { [yes_no, if_yes, if_no, plain] }

    it 'has a branch per answer' do
      expect(clusters.size).to eq(1)
      expect(sources(clusters.first)).to eq([yes_no])
      expect(clusters.first.members).to eq([if_yes, if_no])
      expect(clusters.first.branches.map { [it.regions[champ_value(1)].values.to_a, it.visible.to_a] }).to contain_exactly([[true], [3]], [[false], [4]])
    end
  end

  context 'with an optional source' do
    let(:type_de_champs) { [number, if_adult] }

    it 'has a blank branch where nothing is displayed' do
      # < 18, 18, > 18, blank
      expect(visible_sets(clusters.first)).to contain_exactly([], [5], [5], [])
      expect(clusters.first.branches.map { it.regions[champ_value(2)] }).to include(Logic::PossibleValues::Blank)
      expect(clusters.first.branches).to all(satisfy { |branch| adult?(branch.regions[champ_value(2)]) == branch.visible.include?(5) })
    end

    def adult?(region) = region != Logic::PossibleValues::Blank && !region.restrict(Logic::GreaterThanEq, 18).empty?
  end

  context 'with an optional checkbox' do
    let(:checkbox) { build(:type_de_champ_checkbox, stable_id: 1, mandatory: false) }
    let(:type_de_champs) { [checkbox, if_yes, if_no] }

    it 'is checked or not, never blank' do
      expect(clusters.first.branches.map { it.regions[champ_value(1)] }).not_to include(Logic::PossibleValues::Blank)
      expect(visible_sets(clusters.first)).to contain_exactly([3], [4])
    end
  end

  context 'with a mandatory checkbox' do
    let(:checkbox) { build(:type_de_champ_checkbox, stable_id: 1, mandatory: true) }
    let(:type_de_champs) { [checkbox, if_yes, if_no] }

    it 'is always checked' do
      expect(visible_sets(clusters.first)).to eq([[3]])
    end
  end

  context 'with members targeting each other' do
    let(:first) { build(:type_de_champ_yes_no, stable_id: 3, mandatory: true, condition: ds_eq(champ_value(4), constant(true))) }
    let(:second) { build(:type_de_champ_yes_no, stable_id: 4, mandatory: true, condition: ds_eq(champ_value(3), constant(true))) }
    let(:type_de_champs) { [first, second] }

    it 'keeps the form order and displays neither' do
      expect(clusters.first.members).to eq([first, second])
      expect(visible_sets(clusters.first)).to all(be_empty)
    end
  end

  context 'with a champ compared to another champ' do
    let(:other) { build(:type_de_champ_integer_number, stable_id: 12, mandatory: true) }
    let(:same) { build(:type_de_champ_text, stable_id: 13, condition: ds_eq(champ_value(2), champ_value(12))) }
    let(:type_de_champs) { [number, other, same] }

    it 'cannot decide it and never displays the dependent' do
      expect(visible_sets(clusters.first)).to all(be_empty)
    end
  end

  context 'with a condition still being written' do
    let(:choice) { build(:type_de_champ_drop_down_list, stable_id: 12, mandatory: true, drop_down_options: []) }
    let(:dependent) { build(:type_de_champ_text, stable_id: 13, condition: ds_eq(champ_value(12), empty)) }
    let(:type_de_champs) { [choice, dependent] }

    it 'never displays the dependent' do
      expect(visible_sets(clusters.first)).to eq([[]])
    end
  end

  context 'with independent sources' do
    let(:type_de_champs) { [yes_no, number, if_yes, if_adult] }

    it 'splits them into clusters' do
      expect(clusters.map { sources(it) }).to eq([[yes_no], [number]])
      expect(clusters.map { it.branches.size }).to eq([2, 4])
    end
  end

  context 'with a champ targeting two sources' do
    let(:both) { build(:type_de_champ_text, stable_id: 7, condition: ds_and([ds_eq(champ_value(1), constant(true)), greater_than_eq(champ_value(2), constant(18))])) }
    let(:type_de_champs) { [yes_no, number, if_yes, if_adult, both] }

    it 'joins the clusters' do
      expect(clusters.size).to eq(1)
      expect(sources(clusters.first)).to eq([yes_no, number])
      expect(clusters.first.branches.size).to eq(8)
      expect(visible_sets(clusters.first)).to contain_exactly([3], [3, 5, 7], [3, 5, 7], [3], [], [5], [5], [])
    end
  end

  context 'with a conditional source' do
    let(:if_yes) { build(:type_de_champ_yes_no, stable_id: 3, mandatory: true, condition: ds_eq(champ_value(1), constant(true))) }
    let(:nested) { build(:type_de_champ_text, stable_id: 8, condition: ds_eq(champ_value(3), constant(true))) }
    let(:either) { build(:type_de_champ_text, stable_id: 9, condition: ds_or([ds_eq(champ_value(3), constant(false)), ds_eq(champ_value(1), constant(false))])) }
    let(:type_de_champs) { [yes_no, if_yes, nested, either] }

    it 'hides what depends on a hidden source, comparison by comparison' do
      cluster = clusters.first

      expect(sources(cluster)).to eq([yes_no, if_yes])
      expect(cluster.members).to eq([if_yes, nested, either])
      # yes_no false hides if_yes, which is not split
      expect(visible_sets(cluster)).to contain_exactly([3, 8], [3, 9], [9])
    end
  end

  context 'with a conditional source moved below its dependent' do
    let(:if_yes) { build(:type_de_champ_yes_no, stable_id: 3, mandatory: true, condition: ds_eq(champ_value(1), constant(true))) }
    let(:nested) { build(:type_de_champ_text, stable_id: 8, condition: ds_eq(champ_value(3), constant(true))) }
    let(:type_de_champs) { [yes_no, nested, if_yes] }

    it 'decides the source first' do
      expect(clusters.first.members).to eq([if_yes, nested])
      expect(visible_sets(clusters.first)).to contain_exactly([3, 8], [3], [])
    end
  end

  context 'with a source no condition can reason about' do
    let(:text) { build(:type_de_champ_text, stable_id: 10) }
    let(:dependent) { build(:type_de_champ_text, stable_id: 11, condition: ds_eq(champ_value(10), constant('a'))) }
    let(:type_de_champs) { [text, dependent] }

    it 'never displays the dependent' do
      expect(visible_sets(clusters.first)).to eq([[]])
    end
  end

  context 'with conditions written before their source changed type' do
    let(:drop_down) { build(:type_de_champ_drop_down_list, stable_id: 10, mandatory: true) }
    let(:multiple) { build(:type_de_champ_multiple_drop_down_list, stable_id: 11, mandatory: true) }
    let(:include_on_drop_down) { build(:type_de_champ_text, stable_id: 12, condition: ds_include(champ_value(10), constant('val1'))) }
    let(:eq_on_multiple) { build(:type_de_champ_text, stable_id: 13, condition: ds_eq(champ_value(11), constant('val1'))) }
    let(:removed_option) { build(:type_de_champ_text, stable_id: 14, condition: ds_include(champ_value(11), constant('removed'))) }
    let(:type_de_champs) { [drop_down, multiple, include_on_drop_down, eq_on_multiple, removed_option] }

    it 'displays the dependents when Logic#compute would' do
      by_source = clusters.index_by { it.sources.first.type_de_champ }

      expect(visible_sets(by_source[drop_down])).to contain_exactly([12], [])
      expect(visible_sets(by_source[multiple])).to all(eq([]))
    end
  end

  context 'with a source gone from the form' do
    let(:type_de_champs) { [if_yes, plain] }

    it 'never displays the dependent' do
      expect(clusters.first.sources).to be_empty
      expect(visible_sets(clusters.first)).to eq([[]])
    end
  end

  context 'with as many branches as the cap can hold' do
    let(:type_de_champs) do
      sources = (1..13).map { build(:type_de_champ_yes_no, stable_id: it, mandatory: true) }
      dependent = build(:type_de_champ_text, stable_id: 100, condition: ds_and(sources.map { ds_eq(champ_value(it.stable_id), constant(true)) }))

      sources + [dependent]
    end

    it 'enumerates the cluster' do
      expect(clusters.first.branches.size).to eq(2**13)
    end

    it 'decides each comparison once per region rather than once per branch' do
      # per source: its values, its two regions, and each region narrowed once by the comparison
      expect(Logic::PossibleValues::Enum).to receive(:new).exactly(13 * 5).times.and_call_original
      expect(clusters.first.branches.size).to eq(2**13)
    end
  end

  context 'with more branches than the cap' do
    let(:type_de_champs) do
      sources = (1..14).map { build(:type_de_champ_yes_no, stable_id: it, mandatory: true) }
      dependent = build(:type_de_champ_text, stable_id: 100, condition: ds_and(sources.map { ds_eq(champ_value(it.stable_id), constant(true)) }))

      sources + [dependent]
    end

    it 'leaves the cluster unenumerated' do
      expect(clusters.first).to be_capped
    end
  end

  context 'with a chain of questions longer than the cap allows crossed' do
    let(:type_de_champs) do
      (1..20).map do |id|
        condition = ds_eq(champ_value(id - 1), constant(true)) if id > 1
        build(:type_de_champ_yes_no, stable_id: id, mandatory: true, condition:)
      end
    end

    it 'splits each question only where it is displayed' do
      # 2^19 crossed; unfolded: a no at one of them, or yes to all
      expect(clusters.first.branches.size).to eq(20)
      expect(visible_sets(clusters.first).map(&:size)).to match_array(0..19)
    end

    it 'leaves the cluster unenumerated past the steps allowed' do
      stub_const('Logic::Branches::MAX_EVALUATIONS', 100)

      expect(clusters.first).to be_capped
    end
  end

  context 'with few enough combinations crossed' do
    let(:type_de_champs) { [yes_no, if_yes, if_no] }

    it 'is not bound by the steps allowed' do
      stub_const('Logic::Branches::MAX_EVALUATIONS', 1)

      expect(clusters.first).not_to be_capped
    end
  end

  context 'with a multiple choice mentioning more options than the cap can hold' do
    let(:options) { (1..30).map { "option #{it}" } }
    let(:choices) { build(:type_de_champ_multiple_drop_down_list, stable_id: 14, mandatory: true, drop_down_options: options) }
    let(:type_de_champs) do
      [choices, *options.each_with_index.map { |option, i| build(:type_de_champ_text, stable_id: 200 + i, condition: ds_include(champ_value(14), constant(option))) }]
    end

    it 'leaves the cluster unenumerated without building the regions' do
      allow(Logic::PossibleValues::Enums).to receive(:new).and_call_original
      expect(Logic::PossibleValues::Enums).not_to receive(:new).with(hash_including(:must_include))
      expect(clusters.first).to be_capped
    end
  end

  context 'with a column value' do
    let(:choice) { build(:type_de_champ_drop_down_list, stable_id: 12, mandatory: true, drop_down_options: ['a', 'b', 'c']) }
    let(:column) { champ_column_value(choice.columns(procedure_id: nil).find { it.type == :enum }) }
    let(:dependent) { build(:type_de_champ_text, stable_id: 13, condition: ds_eq(column, constant('a'))) }
    let(:type_de_champs) { [choice, dependent] }

    it 'reads the column values' do
      expect(clusters.first.sources.map(&:libelle)).to eq([choice.libelle])
      expect(visible_sets(clusters.first)).to contain_exactly([13], [])
    end

    context 'with the champ also read as a value' do
      let(:by_value) { build(:type_de_champ_text, stable_id: 15, condition: ds_eq(champ_value(12), constant('b'))) }
      let(:type_de_champs) { [choice, dependent, by_value] }

      it 'is a source of its own' do
        expect(clusters.first.sources.map(&:term)).to eq([column, champ_value(12)])
        expect(clusters.first.branches.size).to eq(4)
      end
    end
  end

  describe 'with repeatable blocks' do
    let(:procedure) { create(:procedure, public_type_de_champs:) }
    let(:type_de_champs) { procedure.draft_revision.public_flat_type_de_champs.to_a }
    let(:block_condition) { nil }
    let(:children) { [] }
    let(:public_type_de_champs) do
      [
        { type: :yes_no, stable_id: 1, mandatory: true },
        { type: :repetition, stable_id: 10, condition: block_condition, children: },
      ]
    end

    def members(cluster) = cluster.members.map(&:stable_id)

    context 'with a champ reading its siblings only' do
      let(:children) do
        [
          { type: :yes_no, stable_id: 11, mandatory: true },
          { type: :text, stable_id: 12, condition: ds_eq(champ_value(11), constant(true)) },
        ]
      end
      let(:block_condition) { ds_eq(champ_value(1), constant(true)) }

      it 'is enumerated within the rows, the block taken as displayed' do
        rows = clusters.find { it.block.present? }

        expect(rows.block.stable_id).to eq(10)
        expect(members(rows)).to eq([12])
        expect(visible_sets(rows)).to contain_exactly([12], [])
        expect(clusters.reject(&:block).map { members(it) }).to eq([[10]])
      end
    end

    context 'with a champ reading a champ outside the block' do
      let(:children) { [{ type: :text, stable_id: 12, condition: ds_eq(champ_value(1), constant(false)) }] }

      it 'joins the cluster outside' do
        expect(clusters.map { [it.block, members(it)] }).to eq([[nil, [12]]])
        expect(visible_sets(clusters.first)).to contain_exactly([12], [])
      end

      context 'when the block is conditional' do
        let(:block_condition) { ds_eq(champ_value(1), constant(true)) }

        it 'is displayed only with its block' do
          expect(clusters.map { members(it) }).to eq([[10, 12]])
          expect(visible_sets(clusters.first)).to contain_exactly([10], [])
        end

        context 'on the same answer' do
          let(:children) { [{ type: :text, stable_id: 12, condition: ds_eq(champ_value(1), constant(true)) }] }

          it 'is displayed with its block' do
            expect(visible_sets(clusters.first)).to contain_exactly([10, 12], [])
          end
        end
      end
    end

    context 'with a champ outside the block reading a champ in it' do
      let(:children) { [{ type: :yes_no, stable_id: 11, mandatory: true }] }
      let(:public_type_de_champs) { super() + [{ type: :text, stable_id: 20, condition: ds_eq(champ_value(11), constant(true)) }] }

      it 'is never displayed' do
        expect(clusters.map { it.sources.size }).to eq([0])
        expect(visible_sets(clusters.first)).to eq([[]])
      end
    end

    context 'with a champ reading a champ of another block' do
      let(:children) { [{ type: :yes_no, stable_id: 11, mandatory: true }] }
      let(:public_type_de_champs) do
        super() + [{ type: :repetition, stable_id: 30, children: [{ type: :text, stable_id: 31, condition: ds_eq(champ_value(11), constant(true)) }] }]
      end

      it 'is never displayed' do
        expect(visible_sets(clusters.first)).to eq([[]])
      end
    end
  end
end
