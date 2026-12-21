import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test, vi } from 'vite-plus/test';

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

type DsfrWindow = Window & { dsfr?: unknown };

suite('LazyModalController', () => {
  let application: Application;
  let element: HTMLElement;
  let button: HTMLButtonElement;
  let frame: HTMLElement;
  let disclose: ReturnType<typeof vi.fn>;

  const modal = () => document.getElementById('lazy-modal-dialog')!;

  beforeEach(async () => {
    disclose = vi.fn();
    (window as DsfrWindow).dsfr = () => ({ modal: { disclose } });

    element = document.createElement('div');
    element.setAttribute('data-controller', 'lazy-modal');
    element.innerHTML = `
      <button
        type="button"
        aria-controls="lazy-modal-dialog"
        data-action="lazy-modal#load"
        src="/modal-content"
      >Open</button>
      <div data-lazy-modal-target="frame">
        <dialog id="lazy-modal-dialog" class="fr-modal"></dialog>
      </div>
    `;
    document.body.appendChild(element);
    button = element.querySelector('button')!;
    frame = element.querySelector('[data-lazy-modal-target="frame"]')!;

    application = Application.start();
    application.register('lazy-modal', LazyModalController);
    await nextFrame();
  });

  afterEach(() => {
    element.remove();
    application.stop();
    delete (window as DsfrWindow).dsfr;
  });

  const concealModal = () =>
    modal().dispatchEvent(new CustomEvent('dsfr.conceal', { bubbles: true }));

  const finishLoading = () =>
    frame.dispatchEvent(new CustomEvent('turbo:frame-load', { bubbles: true }));

  test('opens the modal once its content has loaded', () => {
    button.click();
    finishLoading();

    expect(disclose).toHaveBeenCalledOnce();
  });

  test('keeps the modal closed when it was closed during loading', () => {
    button.click();
    concealModal();
    finishLoading();

    expect(disclose).not.toHaveBeenCalled();
  });

  test('opens the modal when it is reopened before the content has loaded', () => {
    button.click();
    concealModal();
    button.click();
    finishLoading();

    expect(disclose).toHaveBeenCalledOnce();
  });

  test('ignores closing another modal', () => {
    const other = document.createElement('dialog');
    other.id = 'other-dialog';
    document.body.appendChild(other);

    button.click();
    other.dispatchEvent(new CustomEvent('dsfr.conceal', { bubbles: true }));
    finishLoading();
    other.remove();

    expect(disclose).toHaveBeenCalledOnce();
  });
});
