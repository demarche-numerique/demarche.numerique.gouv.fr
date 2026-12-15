# frozen_string_literal: true

# These read the shape schema.rb loads, not the migrations: the swap and the
# id_int4 drop never run in the suite.
describe ChampData do
  describe 'the champs primary key' do
    let(:connection) { ActiveRecord::Base.connection }

    it 'is the bigint column, fed by the sequence' do
      expect(connection.primary_key('champs')).to eq('id')
      expect(connection.columns('champs').find { it.name == 'id' }.sql_type).to eq('bigint')
    end

    it 'owns the sequence it draws from' do
      owner = connection.select_value(<<~SQL.squish)
        SELECT a.attname FROM pg_depend d
        JOIN pg_attribute a ON a.attrelid = d.refobjid AND a.attnum = d.refobjsubid
        WHERE d.objid = 'champs_id_seq'::regclass AND d.deptype = 'a'
      SQL

      expect(owner).to eq('id')
    end

    it 'still carries the geo_areas foreign key' do
      definition = connection.select_value(<<~SQL.squish)
        SELECT pg_get_constraintdef(oid) FROM pg_constraint
        WHERE conrelid = 'geo_areas'::regclass AND contype = 'f'
      SQL

      expect(definition).to eq('FOREIGN KEY (champ_id) REFERENCES champs(id)')
    end

    it 'leaves no rollback column nor mirror trigger behind' do
      triggers = connection.select_values(<<~SQL.squish)
        SELECT tgname FROM pg_trigger
        WHERE tgrelid = 'champs'::regclass AND NOT tgisinternal
      SQL

      expect(connection.column_exists?(:champs, :id_int4)).to be(false)
      expect(triggers).to be_empty
    end
  end
end
