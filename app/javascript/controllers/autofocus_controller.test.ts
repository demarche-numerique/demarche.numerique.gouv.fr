import { Application } from '@hotwired/stimulus';
import { afterEach, beforeEach, expect, suite, test } from 'vite-plus/test';

import { AutofocusController } from './autofocus_controller';

const nextFrame = () => new Promise(requestAnimationFrame);

suite('AutofocusController', () => {
  let application: Application;
  let errors: Error[];

  const connect = async (html: string) => {
    document.body.innerHTML = html;
    await nextFrame();
    return document.body.firstElementChild as HTMLElement;
  };

  beforeEach(() => {
    application = Application.start();
    errors = [];
    application.handleError = (error) => errors.push(error);
    application.register('autofocus', AutofocusController);
  });

  afterEach(() => {
    document.body.innerHTML = '';
    application.stop();
  });

  test('focuses an input and selects its text', async () => {
    const input = (await connect(
      '<input data-controller="autofocus" value="libellé">'
    )) as HTMLInputElement;

    expect(document.activeElement).toBe(input);
    expect([input.selectionStart, input.selectionEnd]).toEqual([0, 7]);
    expect(errors).toEqual([]);
  });

  test('focuses a button, which has a value and no text to select', async () => {
    const button = await connect(
      '<button type="button" data-controller="autofocus">Propriétés</button>'
    );

    expect(document.activeElement).toBe(button);
    expect(errors).toEqual([]);
  });
});
