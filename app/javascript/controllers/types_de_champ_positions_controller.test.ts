import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test } from 'vite-plus/test';

import { TypesDeChampPositionsController } from './types_de_champ_positions_controller';

const nextFrame = () => new Promise(requestAnimationFrame);
// Stimulus sees a mutation in a microtask, the controller renumbers on the
// frame after: two frames let both happen.
const renumbered = async () => {
  await nextFrame();
  await nextFrame();
};

// Mirrors NodeComponent and ChampComponent: the number sits in the footer of
// the card, a repeatable block holds its own list of cards.
const card = (libelle: string, position: number, block = '') => `
  <li class="type-de-champ" data-libelle="${libelle}" data-types-de-champ-positions-target="card">
    <div class="type-de-champ-container">
      <div class="section head"></div>
      ${block}
      <div class="section footer"><div class="position">${position}</div></div>
    </div>
  </li>`;

const block = (id: string, cards: string) =>
  `<ul class="types-de-champ-block" id="${id}">${cards}<li class="hidden"><select></select></li></ul>`;

suite('TypesDeChampPositionsController', () => {
  let application: Application;
  let root: HTMLElement;

  const positions = () =>
    Array.from(root.querySelectorAll<HTMLElement>('li.type-de-champ')).map(
      (li) =>
        `${li.dataset.libelle}:${li.querySelector(':scope > div > .footer > .position')!.textContent!.trim()}`
    );

  beforeEach(async () => {
    root = document.createElement('div');
    root.dataset.controller = 'types-de-champ-positions';
    root.innerHTML = block(
      'root',
      card('a', 1) +
        card('b', 2, block('bloc', card('b1', 1) + card('b2', 2))) +
        card('c', 3)
    );
    document.body.append(root);
    application = Application.start();
    application.register(
      'types-de-champ-positions',
      TypesDeChampPositionsController
    );
    await renumbered();
  });

  afterEach(() => {
    application.stop();
    root.remove();
  });

  test('renumbers the cards after an insertion', async () => {
    root
      .querySelector('#root > li')!
      .insertAdjacentHTML('afterend', card('new', 1));
    await renumbered();

    expect(positions()).toEqual(['a:1', 'new:2', 'b:3', 'b1:1', 'b2:2', 'c:4']);
  });

  test('renumbers each list after removals, in a block as at the root', async () => {
    root.querySelector('#bloc > li')!.remove();
    root.querySelector('#root > li')!.remove();
    await renumbered();

    expect(positions()).toEqual(['b:1', 'b2:1', 'c:2']);
  });

  test('marks the first and the last card of each list', async () => {
    root.querySelector('#bloc > li[data-libelle="b2"]')!.remove();
    root
      .querySelector('#root > li[data-libelle="c"]')!
      .insertAdjacentHTML('afterend', card('d', 1));
    await renumbered();

    const ends = Array.from(
      root.querySelectorAll<HTMLElement>('li.type-de-champ')
    ).map(
      (li) =>
        `${li.dataset.libelle}:${['first', 'last'].filter((name) => li.classList.contains(name)).join(' ')}`
    );
    expect(ends).toEqual(['a:first', 'b:', 'b1:first last', 'c:', 'd:last']);
  });

  test('renumbers the cards after a move', async () => {
    const list = root.querySelector('#root')!;
    const [a, b] = list.querySelectorAll(':scope > li.type-de-champ');
    b.after(a);
    await renumbered();

    expect(positions()).toEqual(['b:1', 'b1:1', 'b2:2', 'a:2', 'c:3']);
  });
});
