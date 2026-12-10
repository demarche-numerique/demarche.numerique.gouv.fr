# frozen_string_literal: true

RSpec.describe StepperBaseComponent, type: :component do
  let(:step_component_class) do
    Class.new(ViewComponent::Base) do
      def call = tag.p("Contenu de l’étape", class: "step-content")
    end
  end

  let(:stepper_class) do
    Class.new(described_class) do
      self.virtual_path = "test_stepper_component"
      attr_accessor :stepper_visible

      def back_link = helpers.link_to("Retour", "/retour")
      def title = "Titre du stepper"
      def step_title = "Étape en cours"
      def next_step_title = "Étape d’après"
      def current_step = 2
      def step_count = 3
      def show_stepper? = stepper_visible
    end
  end

  let(:stepper_visible) { true }
  let(:component) { stepper_class.new(step_component: step_component_class.new).tap { it.stepper_visible = stepper_visible } }

  before do
    stub_const("TestStepComponent", step_component_class)
    stub_const("TestStepperComponent", stepper_class)
  end

  subject(:page) { render_inline(component) }

  it 'renders the back link, the title, the stepper and the step component' do
    container = page.at_css('.fr-container.fr-mt-6w.fr-mb-15w')
    expect(container.at_css('a[href="/retour"]').text).to eq('Retour')
    expect(container.at_css('h3.fr-my-3w').text.strip).to eq('Titre du stepper')

    stepper = container.at_css('.fr-stepper')
    expect(stepper.at_css('h2.fr-stepper__title').text).to eq('Étape en cours')
    expect(stepper.at_css('span.fr-stepper__state').text).to eq('Étape 2 sur 3')
    steps = stepper.at_css('.fr-stepper__steps')
    expect(steps['data-fr-current-step']).to eq('2')
    expect(steps['data-fr-steps']).to eq('3')
    expect(stepper.at_css('p.fr-stepper__details span.fr-text--bold').text).to eq('Étape suivante :')
    expect(stepper.at_css('p.fr-stepper__details').text.squish).to eq('Étape suivante : Étape d’après')

    expect(container.at_css('p.step-content').text).to eq('Contenu de l’étape')
  end

  context 'with a header' do
    let(:component) { super().tap { it.with_header { "En-tête" } } }

    it 'renders the header after the title' do
      expect(page.at_css('.fr-container').text).to match(/Titre du stepper\s+En-tête/)
    end
  end

  context 'in English' do
    around { |example| I18n.with_locale(:en) { example.run } }

    it 'translates the step state and the next step label' do
      expect(page.at_css('.fr-stepper__state').text).to eq('Step 2 of 3')
      expect(page.at_css('.fr-stepper__details').text.squish).to eq('Next step: Étape d’après')
    end
  end

  context 'when the stepper is hidden' do
    let(:stepper_visible) { false }

    it 'renders the step component without the stepper' do
      expect(page).to have_no_css('.fr-stepper')
      expect(page).to have_css('p.step-content')
    end
  end
end
