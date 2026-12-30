import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test } from 'vite-plus/test';

import { ConditionTargetsLibellesController } from './condition_targets_libelles_controller';

const nextFrame = () => new Promise(requestAnimationFrame);
const target = (stableId: number) =>
  `{"term":"Logic::ChampValue","stable_id":${stableId}}`;

// What TypesDeChampEditor::ConditionTargetsTemplateComponent renders
const template = (version: string, libelles: Record<number, string>) => `
  <div id="condition-targets-template" hidden data-controller="condition-targets-libelles" data-condition-targets-libelles-version-value="${version}">
    <select disabled>
      ${Object.entries(libelles)
        .map(
          ([stableId, libelle]) =>
            `<option value='${target(Number(stableId))}'>${libelle}</option>`
        )
        .join('')}
      <option disabled>Partie</option>
    </select>
  </div>`;

// a row reduced to its chosen target, and a list already filled in
const rows = `
  <select id="reduced" data-controller="condition-targets-template">
    <option value='{"term":"Logic::Empty"}'>Sélectionner</option>
    <option value='${target(2)}' selected>Q2</option>
  </select>
  <select id="filled" data-controller="condition-targets-template">
    <option value='{"term":"Logic::Empty"}'>Sélectionner</option>
    <option disabled>Partie</option>
    <option value='${target(2)}'>Q2</option>
    <option value='${target(5)}' selected>Q5</option>
  </select>
  <select id="other"><option value='${target(2)}'>Q2</option></select>`;

suite('ConditionTargetsLibellesController', () => {
  let application: Application;
  let root: HTMLElement;

  const texts = (id: string) =>
    Array.from(root.querySelector<HTMLSelectElement>(`#${id}`)!.options).map(
      (option) => option.text
    );

  beforeEach(async () => {
    root = document.createElement('div');
    root.innerHTML = template('v1', { 2: 'Q2', 5: 'Q5' }) + rows;
    document.body.append(root);
    application = Application.start();
    application.register(
      'condition-targets-libelles',
      ConditionTargetsLibellesController
    );
    await nextFrame();
  });

  afterEach(() => {
    application.stop();
    root.remove();
  });

  test('copies a new libelle into the lists of targets, the chosen target kept', async () => {
    const element = root.querySelector('#condition-targets-template')!;
    element.querySelector('option')!.text = 'Q2 renamed';
    element.setAttribute('data-condition-targets-libelles-version-value', 'v2');
    await nextFrame();

    expect(texts('reduced')).toEqual(['Sélectionner', 'Q2 renamed']);
    expect(texts('filled')).toEqual([
      'Sélectionner',
      'Partie',
      'Q2 renamed',
      'Q5'
    ]);
    expect(root.querySelector<HTMLSelectElement>('#filled')!.value).toEqual(
      target(5)
    );
  });

  test('copies the libelles of a template brought again by a stream', async () => {
    root
      .querySelector('#condition-targets-template')!
      .replaceWith(
        document
          .createRange()
          .createContextualFragment(template('v2', { 2: 'Q2 renamed' }))
      );
    await nextFrame();

    expect(texts('reduced')).toEqual(['Sélectionner', 'Q2 renamed']);
    // a list of another controller is left alone
    expect(texts('other')).toEqual(['Q2']);
  });
});
