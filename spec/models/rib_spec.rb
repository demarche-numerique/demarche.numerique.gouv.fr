# frozen_string_literal: true

describe RIB do
  describe '#account_holder_matches?' do
    def matches?(account_holder, **applicant) = RIB.new(account_holder:).account_holder_matches?(**applicant)

    context 'with a personne physique' do
      it 'needs the first name and the last name, in any order' do
        expect(matches?("M JEAN DUPONT\n12 RUE DE LA PAIX\n75002 PARIS", first_name: 'Jean', last_name: 'Dupont')).to eq(true)
        expect(matches?('MME LEFEVRE JEAN PIERRE', first_name: 'Jean-Pierre', last_name: 'Lefèvre')).to eq(true)
        expect(matches?('M JEAN DUPONT', first_name: 'Marie', last_name: 'Dupont')).to eq(false)
        expect(matches?('M JEAN MARTIN', first_name: 'Jean', last_name: 'Dupont')).to eq(false)
        expect(matches?('M JEAN MARTINEZ', first_name: 'Jean', last_name: 'Martin')).to eq(false)
      end

      it 'only needs the first first name' do
        expect(matches?('M XAVIER JULIEN', first_name: 'Xavier Jean-Marie', last_name: 'Julien')).to eq(true)
        expect(matches?('M JEAN MARIE JULIEN', first_name: 'Xavier Jean-Marie', last_name: 'Julien')).to eq(false)
      end

      it 'only needs the last name on a joint account' do
        expect(matches?("M OU MME DUPONT\n1 RUE X", first_name: 'Jean', last_name: 'Dupont')).to eq(true)
        expect(matches?('MONSIEUR ET MADAME DUPONT', first_name: 'Jean', last_name: 'Dupont')).to eq(true)
        expect(matches?('M DUPONT', first_name: 'Jean', last_name: 'Dupont')).to eq(false)
        expect(matches?('M OU MME MARTIN', first_name: 'Jean', last_name: 'Dupont')).to eq(false)
        expect(matches?('M OU MME MARTINEZ', first_name: 'Jean', last_name: 'Martin')).to eq(false)
      end

      it 'only needs the last name without a first name' do
        expect(matches?('M DUPONT', first_name: nil, last_name: 'Dupont')).to eq(true)
        expect(matches?('M MARTIN', first_name: nil, last_name: 'Dupont')).to eq(false)
      end

      it 'only leaves out civilities, particles being part of the name' do
        expect(matches?('M JEAN LE GOFF', first_name: 'Jean', last_name: 'Le Goff')).to eq(true)
        expect(matches?('M JEAN LEGOFF', first_name: 'Jean', last_name: 'Le Goff')).to eq(true)
        expect(matches?('M LEGOFF JEAN', first_name: 'Jean', last_name: 'Le Goff')).to eq(true)
        expect(matches?('M OU MME LE', first_name: 'Van', last_name: 'Le')).to eq(true)
        expect(matches?('M VAN NGUYEN', first_name: 'Van', last_name: 'Le')).to eq(false)
        expect(matches?('M JOAO PEREIRA', first_name: 'João', last_name: 'Sá')).to eq(false)
      end

      it 'glues a name over its apostrophe, M being no civility there' do
        expect(matches?('MME AWA MBAYE', first_name: 'Awa', last_name: "M'Baye")).to eq(true)
        expect(matches?("MME AWA M'BAYE", first_name: 'Awa', last_name: 'M’Baye')).to eq(true)
        expect(matches?('MME AWA BAYE', first_name: 'Awa', last_name: "M'Baye")).to eq(false)
        expect(matches?('M D ALMEIDA JEAN', first_name: 'Jean', last_name: "D'Almeida")).to eq(true)
      end

      it 'cannot tell without a last name' do
        expect(matches?('M JEAN', first_name: 'Jean', last_name: nil)).to be_nil
      end
    end

    context 'with a personne morale' do
      it 'leaves out legal forms and linking words' do
        expect(matches?("L'ATELIER DU BOIS", organisation_name: 'SARL L’Atelier du bois')).to eq(true)
        expect(matches?('ATELIER BOIS', organisation_name: "L'Atelier du bois")).to eq(true)
        expect(matches?("MOULIN\n2 CHEMIN DES PRES", organisation_name: 'G.A.E.C. du Moulin')).to eq(true)
      end

      it 'reads dotted and spelled out legal forms' do
        expect(matches?('DES TILLEULS E.A.R.L.', organisation_name: 'EARL des Tilleuls')).to eq(true)
        expect(matches?('GAEC DU MOULIN', organisation_name: "Groupement agricole d'exploitation en commun du Moulin")).to eq(true)
        expect(matches?('SOCIETE A RESPONSABILITE LIMITEE DUPONT', organisation_name: 'SARL Dupont')).to eq(true)
      end

      it 'reads a dotted legal form glued to the name' do
        expect(matches?('E.A.R.L.DUPONT', organisation_name: 'EARL Dupont')).to eq(true)
        expect(matches?('G.A.E.C.MOULIN', organisation_name: 'GAEC du Moulin')).to eq(true)
      end

      it 'reads a dotted legal form missing its last dot' do
        expect(matches?('SARL DUPONT', organisation_name: 'S.A.R.L Dupont')).to eq(true)
        expect(matches?('S.A DUPONT', organisation_name: 'SA Dupont')).to eq(true)
      end

      it 'reads every legal form, abbreviated or expanded' do
        RIB::LEGAL_FORMS.each do |abbreviation, expanded|
          expect(matches?("#{abbreviation} DUPONT", organisation_name: "#{expanded} Dupont")).to eq(true), expanded
          expect(matches?("#{expanded} DUPONT", organisation_name: "#{abbreviation} Dupont")).to eq(true), abbreviation
        end
      end

      it 'matches words glued differently, from 6 letters' do
        expect(matches?("LEROYMERLIN FRANCE\n1 RUE CHANZY", organisation_name: 'Leroy Merlin France')).to eq(true)
        expect(matches?('LEROYMERLIN FRANCE', organisation_name: 'Leroy Merlin de France')).to eq(true)
        expect(matches?('LEROYMERLIN DE FRANCE', organisation_name: 'Leroy Merlin France')).to eq(true)
        expect(matches?('TAXI DUBOIS', organisation_name: 'Ta Xi')).to eq(false)
      end

      it 'only glues whole words' do
        expect(matches?('DUPONTEL', organisation_name: 'Dupont')).to eq(false)
        expect(matches?('LEROYMERLINS FRANCE', organisation_name: 'Leroy Merlin France')).to eq(false)
      end

      it 'leaves out société, abbreviated or not' do
        expect(matches?('STE DUPONT', organisation_name: 'Société Dupont')).to eq(true)
        expect(matches?('SOCIETE DUPONT', organisation_name: 'Sté Dupont')).to eq(true)
      end

      it 'cannot tell without a raison sociale, or with one made of left out words' do
        expect(matches?('GRTGAZ', organisation_name: nil)).to be_nil
        expect(matches?('SCI A ET D', organisation_name: 'SCI A et D')).to be_nil
      end
    end

    it 'leaves the address out when the OCR split it from the name' do
      rib = RIB.new(account_holder: "M JEAN MARTIN\n12 RUE DUPONT", account_holder_name: 'M JEAN MARTIN', account_holder_address: '12 RUE DUPONT')

      expect(rib.account_holder_matches?(first_name: 'Jean', last_name: 'Dupont')).to eq(false)
      expect(rib.account_holder_matches?(first_name: 'Jean', last_name: 'Martin')).to eq(true)
      expect(rib.account_holder_matches?(organisation_name: 'Dupont')).to eq(false)
    end

    it 'cannot tell when the account holder could not be read' do
      expect(matches?(nil, first_name: 'Jean', last_name: 'Dupont')).to be_nil
      expect(matches?(nil, organisation_name: 'GRTGAZ')).to be_nil
      expect(matches?('M.', first_name: 'Jean', last_name: 'Dupont')).to be_nil
      expect(matches?('SARL', organisation_name: 'GRTGAZ')).to be_nil
    end
  end
end
