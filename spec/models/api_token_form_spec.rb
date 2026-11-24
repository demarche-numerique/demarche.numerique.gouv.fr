# frozen_string_literal: true

describe APITokenForm do
  let(:admin) { administrateurs.default }
  let(:token) { APIToken.generate(admin).first }

  describe 'validations' do
    subject(:form) { described_class.new(administrateur: admin, name: 'Test', access: 'read', target: 'all', lifetime: 'oneWeek', **attributes) }

    let(:procedure) { procedures.individual }

    before do
      stub_const('APIToken::MAX_LIFETIME', 365.days)
      form.validate
    end

    context 'with an owned procedure, custom networks and a custom lifetime' do
      let(:attributes) do
        {
          target: 'custom',
          procedure_ids: [procedure.id.to_s],
          network_filtering: 'customNetworks',
          networks: '192.168.1.0/24 2001:41d0:304:400::52f/128',
          lifetime: 'custom',
          custom_lifetime: 3.months.from_now.to_date.iso8601,
        }
      end

      it { expect(form.errors).to be_empty }
    end

    context 'without a name' do
      let(:attributes) { { name: '' } }

      it { expect(form.errors).to be_of_kind(:name, :blank) }
    end

    context 'with a procedure the administrateur does not administer' do
      let(:admin) { administrateurs.blank }
      let(:attributes) { { target: 'custom', procedure_ids: [procedure.id.to_s] } }

      it { expect(form.errors).to be_of_kind(:allowed_procedure_ids, :blank) }
    end

    context 'with an invalid network' do
      let(:attributes) { { network_filtering: 'customNetworks', networks: '192.168.1.0/24 bad' } }

      it { expect(form.errors).to be_of_kind(:networks, :invalid) }
    end

    context 'with a network range wider than allowed' do
      let(:attributes) { { network_filtering: 'customNetworks', networks: '192.168.0.0/16' } }

      it { expect(form.errors).to be_of_kind(:networks, :too_wide) }
    end

    context 'with networks entered by hand but left empty' do
      let(:attributes) { { network_filtering: 'customNetworks', networks: ' ' } }

      it { expect(form.errors).to be_of_kind(:networks, :blank) }
    end

    context 'with an infinite lifetime' do
      let(:attributes) { { lifetime: 'infinite' } }

      it { expect(form.errors).to be_of_kind(:expires_at, :blank) }
    end

    context 'with an unparsable custom lifetime' do
      let(:attributes) { { lifetime: 'custom', custom_lifetime: 'not a date' } }

      it { expect(form.errors).to be_of_kind(:expires_at, :blank) }
    end

    context 'with a custom lifetime in the past' do
      let(:attributes) { { lifetime: 'custom', custom_lifetime: Date.yesterday.iso8601 } }

      it { expect(form.errors).to be_of_kind(:expires_at, :greater_than_or_equal_to) }
    end

    context 'with a custom lifetime beyond the cap' do
      let(:attributes) { { lifetime: 'custom', custom_lifetime: (APIToken.max_expires_at + 1.day).iso8601 } }

      it { expect(form.errors).to be_of_kind(:expires_at, :less_than_or_equal_to) }
    end
  end

  describe '.from_token' do
    subject(:form) { described_class.from_token(token, administrateur: admin) }

    context 'with a full-access, read-write token with custom networks' do
      before do
        token.update!(
          name: 'Mon jeton',
          write_access: true,
          allowed_procedure_ids: nil,
          authorized_networks: [IPAddr.new('192.168.1.0/24'), IPAddr.new('10.0.0.0/24')]
        )
      end

      it 'derives the correct form fields' do
        expect(form).to have_attributes(
          name: 'Mon jeton',
          target: 'all',
          access: 'read_write',
          network_filtering: 'customNetworks',
          networks: '192.168.1.0/24 10.0.0.0/24'
        )
      end
    end

    context 'with a read-only token restricted to specific procedures' do
      let(:procedure) { procedures.individual }

      before do
        token.update!(
          write_access: false,
          allowed_procedure_ids: [procedure.id],
          authorized_networks: []
        )
      end

      it 'derives the correct form fields' do
        expect(form).to have_attributes(
          target: 'custom',
          procedure_ids: [procedure.id],
          access: 'read',
          network_filtering: 'autoAssign',
          networks: nil
        )
      end
    end

    context 'with a token whose list has been emptied' do
      before { token.update!(allowed_procedure_ids: []) }

      it 'keeps a restricted target' do
        expect(form.target).to eq('custom')
      end
    end

    context 'with an old token open to every address' do
      before { token.update!(requires_ip_filtering: false, authorized_networks: []) }

      it 'asks for the networks' do
        expect(form).to have_attributes(network_filtering: 'customNetworks', networks: nil)
      end
    end

    context 'with the full access token of a co-administrateur' do
      subject(:form) { described_class.from_token(token, administrateur: reader) }

      let(:reader) { administrateurs.blank }

      before do
        procedures.individual.administrateurs << reader
        token.update!(name: 'Prod')
      end

      it 'restricts the copy to the shared procedures, following their clones' do
        expect(form).to have_attributes(
          administrateur: reader,
          name: 'Prod (copie)',
          target: 'custom',
          procedure_ids: [procedures.individual.id],
          follows_clones: true
        )
      end
    end
  end
end
