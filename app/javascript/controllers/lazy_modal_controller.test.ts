import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test } from 'vite-plus/test';

import LazyModalController from './lazy_modal_controller';

const nextFrame = () => new Promise(requestAnimationFrame);

suite('LazyModalController', () => {
  let application: Application;
  let element: HTMLElement;

  const frame = () => element.querySelector('turbo-frame') as HTMLElement;

  const render = async ({
    frameSrc,
    buttonSrc,
    withLoading
  }: {
    frameSrc: string;
    buttonSrc: string;
    withLoading: boolean;
  }) => {
    element.innerHTML = `
      <button type="button" data-action="lazy-modal#load" src="${buttonSrc}">Actions</button>
      ${withLoading ? '<template data-lazy-modal-target="loading"><p>Chargement…</p></template>' : ''}
      <turbo-frame data-lazy-modal-target="frame" src="${frameSrc}"><p>Dossier 889</p></turbo-frame>
    `;
    await nextFrame();
    element.querySelector('button')!.click();
  };

  beforeEach(async () => {
    application = Application.start();
    application.register('lazy-modal', LazyModalController);
    element = document.createElement('div');
    element.setAttribute('data-controller', 'lazy-modal');
    document.body.appendChild(element);
    await nextFrame();
  });

  afterEach(() => {
    element.remove();
    application.stop();
  });

  test('replaces the previous content with the loading template when another source is loaded', async () => {
    await render({
      frameSrc: '/dossiers/889/actions',
      buttonSrc: '/dossiers/888/actions',
      withLoading: true
    });

    expect(frame().textContent).toContain('Chargement…');
    expect(frame().textContent).not.toContain('Dossier 889');
  });

  test('replaces the previous content with the loading template when the same source is loaded again', async () => {
    await render({
      frameSrc: '/dossiers/889/actions',
      buttonSrc: '/dossiers/889/actions',
      withLoading: true
    });

    expect(frame().textContent).toContain('Chargement…');
    expect(frame().textContent).not.toContain('Dossier 889');
  });

  test('keeps the content when no loading template is given', async () => {
    await render({
      frameSrc: '/dossiers/889/actions',
      buttonSrc: '/dossiers/888/actions',
      withLoading: false
    });

    expect(frame().textContent).toContain('Dossier 889');
  });
});
