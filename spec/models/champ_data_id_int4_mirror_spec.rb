# frozen_string_literal: true

describe ChampData do
  describe 'the champs.id_int4 mirror trigger' do
    let(:dossier) { dossiers.en_construction }
    let(:connection) { ActiveRecord::Base.connection }

    def insert_champ(columns: '', values: '', stable_id:)
      connection.select_one(<<~SQL.squish)
        INSERT INTO champs (#{columns} type, stream, private, stable_id, dossier_id, created_at, updated_at)
        VALUES (#{values} 'Champs::TextChamp', #{connection.quote(Dossier::MAIN_STREAM)},
                false, #{stable_id}, #{dossier.id}, now(), now())
        RETURNING id, id_int4
      SQL
    end

    # Asserted at the SQL level on purpose: the mirror is a database trigger, so
    # it must hold for every insert, including the ones that bypass the models
    # (backfills, maintenance tasks, raw COPY).
    it 'fills id_int4 with the id assigned on insert' do
      row = insert_champ(stable_id: -1)

      expect(row['id_int4']).to eq(row['id'])
    end

    it 'fills id_int4 for champs created through the models' do
      champ = dossier.champs.first.dup
      champ.stable_id = -2
      champ.save!

      # id_int4 is in ignored_columns, so it can only be read back in SQL.
      id_int4 = connection.select_value("SELECT id_int4 FROM champs WHERE id = #{champ.id}")
      expect(id_int4).to eq(champ.id)
    end

    # The moment reversibility expires: an id above the int4 ceiling cannot be
    # mirrored, and the trigger must leave the column NULL rather than raise
    # "integer out of range" and fail the insert.
    it 'leaves id_int4 NULL for an id beyond the int4 ceiling' do
      row = insert_champ(columns: 'id,', values: '3000000000,', stable_id: -3)

      expect(row['id']).to eq(3_000_000_000)
      expect(row['id_int4']).to be_nil
    end

    it 'is installed by db:schema:load, which schema.rb cannot express' do
      trigger = connection.select_value(<<~SQL.squish)
        SELECT tgname FROM pg_trigger
        WHERE tgrelid = 'champs'::regclass AND NOT tgisinternal
      SQL

      expect(trigger).to eq('champs_mirror_id_int4')
    end
  end

  describe 'the primary key after the swap' do
    let(:connection) { ActiveRecord::Base.connection }

    it 'is the bigint column, fed by the sequence' do
      expect(connection.primary_key('champs')).to eq('id')
      expect(connection.columns('champs').find { it.name == 'id' }.sql_type).to eq('bigint')
    end

    # Without ALTER SEQUENCE ... OWNED BY champs.id, dropping id_int4 later would
    # drop the sequence with it and take the primary key down in production.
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
  end
end
