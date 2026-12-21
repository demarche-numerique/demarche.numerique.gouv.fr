import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test } from 'vite-plus/test';

import { ConditionTargetsTemplateController } from './condition_targets_template_controller';

const nextFrame = () => new Promise(requestAnimationFrame);
const empty = '{"term":"Logic::Empty"}';
const target = (stableId: number) =>
  `{"term":"Logic::ChampValue","stable_id":${stableId}}`;

// What TypesDeChampEditor::ConditionTargetsTemplateComponent renders
const entry = (stableId: number, libelle: string, repetition?: number) =>
  `<option value='${target(stableId)}' data-stable-id="${stableId}" ${repetition ? `data-repetition="${repetition}"` : ''}>${libelle}</option>`;
const other = (stableId: number, repetition?: number) =>
  `<option disabled data-stable-id="${stableId}" ${repetition ? `data-repetition="${repetition}"` : ''}></option>`;
const section = (stableId: number, libelle: string, repetition?: number) =>
  `<option disabled data-stable-id="${stableId}" data-section="true" ${repetition ? `data-repetition="${repetition}"` : ''}>${libelle}</option>`;

const template = (version: string, entries: string) =>
  `<div id="condition-targets-template" hidden data-turbo-force="server" data-condition-targets-libelles-version-value="${version}"><select disabled>${entries}</select></div>`;

// Q2 out of any section, a section holding no target, a section holding a
// nested header (not at the top of the tree) and Q5, a repetition holding a
// section and Q72, then a text
const FORM =
  entry(2, 'Q2') +
  section(1, 'Empty part') +
  other(6) +
  section(3, 'Part') +
  other(4) +
  entry(5, 'Q5') +
  other(7) +
  section(71, 'Repeated part', 7) +
  entry(72, 'Q72', 7) +
  other(73, 7) +
  other(8);

const row = (stableId: number, selected?: number) => `
  <select id="row" data-controller="condition-targets-template" data-condition-targets-template-stable-id-value="${stableId}">
    <option value='${empty}'>Sélectionner</option>
    ${selected ? `<option value='${target(selected)}' selected>Q${selected}</option>` : ''}
  </select>`;

suite('ConditionTargetsTemplateController', () => {
  let application: Application;
  let root: HTMLElement;

  const select = () => root.querySelector<HTMLSelectElement>('#row')!;
  const options = () =>
    Array.from(select().options).map(
      (option) => `${option.disabled ? '-' : ''}${option.text}`
    );

  const mount = async (html: string) => {
    root.innerHTML = html;
    await nextFrame();
  };

  beforeEach(() => {
    root = document.createElement('div');
    document.body.append(root);
    application = Application.start();
    application.register(
      'condition-targets-template',
      ConditionTargetsTemplateController
    );
  });

  afterEach(() => {
    application.stop();
    root.remove();
  });

  test('offers the targets above a root champ, grouped under the sections at the top of the tree', async () => {
    await mount(template('v1', FORM) + row(8, 5));
    select().dispatchEvent(new Event('mousedown'));

    expect(options()).toEqual(['Sélectionner', 'Q2', '-Part', 'Q5']);
    expect(select().value).toEqual(target(5));
  });

  test('offers its siblings above a repeated champ, then the targets above the repetition', async () => {
    await mount(template('v1', FORM) + row(73));
    select().dispatchEvent(new Event('focus'));

    // Q2, out of any section, falls under the last section met
    expect(options()).toEqual([
      'Sélectionner',
      '-Repeated part',
      'Q72',
      'Q2',
      '-Part',
      'Q5'
    ]);
    expect(select().selectedIndex).toEqual(0);
  });

  test('leaves « Sélectionner » chosen when the target is no longer above', async () => {
    await mount(template('v1', FORM) + row(5, 72));
    select().dispatchEvent(new Event('keydown'));

    expect(options()).toEqual(['Sélectionner', 'Q2']);
    expect(select().selectedIndex).toEqual(0);
  });

  test('offers each column of a champ in column mode, the template listing it once per column', async () => {
    const column = (stableId: number, columnId: string) =>
      `{"term":"Logic::ChampColumnValue","stable_id":${stableId},"column_id":"type_de_champ/${stableId}${columnId}"}`;
    const columnEntry = (stableId: number, columnId: string, label: string) =>
      `<option value='${column(stableId, columnId)}' data-stable-id="${stableId}">${label}</option>`;
    const columns =
      section(1, 'Part') +
      columnEntry(2, '-$.department_code', 'Address – Département') +
      columnEntry(2, '-$.region_code', 'Address – Région') +
      other(3) +
      columnEntry(4, '', 'Q4');

    await mount(template('v1', columns) + row(4));
    select().dispatchEvent(new Event('mousedown'));
    expect(options()).toEqual([
      'Sélectionner',
      '-Part',
      'Address – Département',
      'Address – Région'
    ]);

    // the champ cited sits after the ones above: none of its columns offered
    root.innerHTML = template('v1', columns) + row(2);
    await nextFrame();
    select().dispatchEvent(new Event('mousedown'));
    expect(options()).toEqual(['Sélectionner']);
  });

  test('fills the list in again once a stream brought it back to its chosen target', async () => {
    await mount(template('v1', FORM) + row(8, 5));
    select().dispatchEvent(new Event('mousedown'));

    // what the morph of a stream does: the options and attributes of the server
    select().innerHTML = `<option value='${empty}'>Sélectionner</option><option value='${target(2)}' selected>Q2</option>`;
    select().removeAttribute('data-condition-targets-filled');
    select().dispatchEvent(new Event('mousedown'));

    expect(options()).toEqual(['Sélectionner', 'Q2', '-Part', 'Q5']);
    expect(select().value).toEqual(target(2));
  });

  test('fills a filled in list in again once a stream changed the template', async () => {
    await mount(template('v1', FORM) + row(8, 2));
    select().dispatchEvent(new Event('mousedown'));

    // Q5 removed, Q2 renamed: the stream replaces the template, not the row
    root
      .querySelector('#condition-targets-template')!
      .replaceWith(
        document
          .createRange()
          .createContextualFragment(
            template('v2', entry(2, 'Q2 renamed') + other(6) + other(8))
          )
      );
    select().dispatchEvent(new Event('mousedown'));

    expect(options()).toEqual(['Sélectionner', 'Q2 renamed']);
    expect(select().value).toEqual(target(2));
  });
});
