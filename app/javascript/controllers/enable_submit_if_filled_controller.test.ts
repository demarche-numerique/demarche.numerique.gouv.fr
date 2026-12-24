import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test } from 'vite-plus/test';

import { EnableSubmitIfFilledController } from './enable_submit_if_filled_controller';

const nextFrame = () => new Promise(requestAnimationFrame);

suite('EnableSubmitIfFilledController', () => {
  let application: Application;
  let form: HTMLFormElement;

  beforeEach(() => {
    application = Application.start();
    application.register(
      'enable-submit-if-filled',
      EnableSubmitIfFilledController
    );
  });

  afterEach(() => {
    form.remove();
    application.stop();
  });

  async function render(value: string) {
    form = document.createElement('form');
    form.setAttribute('data-controller', 'enable-submit-if-filled');
    form.innerHTML = `
      <input type="text" data-enable-submit-if-filled-target="input"
        data-action="input->enable-submit-if-filled#fill">
      <button type="submit" disabled data-enable-submit-if-filled-target="submit">Renommer</button>`;
    form.querySelector('input')!.value = value;
    document.body.appendChild(form);
    await nextFrame();
    return form.querySelector('button')!;
  }

  test('enables the button when the field is already filled on load', async () => {
    const button = await render('Groupe A');

    expect(button.disabled).toBe(false);
  });

  test('keeps the button disabled when the field is empty or blank on load', async () => {
    expect((await render('')).disabled).toBe(true);
    form.remove();
    expect((await render('   ')).disabled).toBe(true);
  });

  test('still follows what is typed', async () => {
    const button = await render('');
    const input = form.querySelector('input')!;

    input.value = 'Groupe B';
    input.dispatchEvent(new Event('input', { bubbles: true }));
    expect(button.disabled).toBe(false);

    input.value = '';
    input.dispatchEvent(new Event('input', { bubbles: true }));
    expect(button.disabled).toBe(true);
  });
});
