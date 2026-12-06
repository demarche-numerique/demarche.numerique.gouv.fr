import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test, vi } from 'vite-plus/test';

const { httpRequest } = vi.hoisted(() => ({
  httpRequest: vi.fn<
    (url: string, init?: RequestInit) => { turbo: () => Promise<void> }
  >(() => ({ turbo: () => Promise.resolve() }))
}));

vi.mock('@utils', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@utils')>()),
  httpRequest
}));

// Imported after the mock so it picks up the fake httpRequest.
const { TypeDeChampEditorController } =
  await import('./type_de_champ_editor_controller');

const nextFrame = () => new Promise(requestAnimationFrame);

// Mirrors the editor: a repeatable block's card holds its own form, then the
// cards of its fields, each with its own controller and form.
const card = (stableId: string, fields = '') => `
  <li data-controller="type-de-champ-editor" id="field_${stableId}">
    <form action="/fields/${stableId}" method="post">
      <input type="text" name="libelle">
      <input type="checkbox" name="mandatory">
    </form>
    ${fields ? `<ul>${fields}</ul>` : ''}
  </li>
`;

suite('TypeDeChampEditorController', () => {
  let application: Application;
  let root: HTMLElement;

  const input = (stableId: string, name: string) =>
    root.querySelector<HTMLInputElement>(
      `#field_${stableId} > form [name="${name}"]`
    )!;

  const savedUrls = () =>
    httpRequest.mock.calls.map(([url]) => new URL(url).pathname);

  const type = async (target: HTMLInputElement) => {
    target.value = 'Nom';
    target.dispatchEvent(new Event('input', { bubbles: true }));
    await vi.runAllTimersAsync();
  };

  const toggle = async (target: HTMLInputElement) => {
    target.checked = !target.checked;
    target.dispatchEvent(new Event('change', { bubbles: true }));
    await vi.runAllTimersAsync();
  };

  beforeEach(async () => {
    application = Application.start();
    application.register('type-de-champ-editor', TypeDeChampEditorController);
    root = document.createElement('ul');
    root.innerHTML = card('block', card('nested'));
    document.body.appendChild(root);
    await nextFrame();
    vi.useFakeTimers();
  });

  afterEach(() => {
    vi.useRealTimers();
    root.remove();
    application.stop();
    httpRequest.mockClear();
  });

  test('typing in a field of a repeatable block saves that field once', async () => {
    await type(input('nested', 'libelle'));

    expect(savedUrls()).toEqual(['/fields/nested']);
  });

  test('toggling a field of a repeatable block saves that field once', async () => {
    await toggle(input('nested', 'mandatory'));

    expect(savedUrls()).toEqual(['/fields/nested']);
  });

  test('typing in the repeatable block itself saves the block once', async () => {
    await type(input('block', 'libelle'));

    expect(savedUrls()).toEqual(['/fields/block']);
  });

  test('toggling the repeatable block itself saves the block once', async () => {
    await toggle(input('block', 'mandatory'));

    expect(savedUrls()).toEqual(['/fields/block']);
  });
});
