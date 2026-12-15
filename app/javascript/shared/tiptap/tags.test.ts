import type { Editor } from '@tiptap/core';
import { afterEach, describe, expect, it } from 'vite-plus/test';

import { createEditor } from './editor';
import { tagDisplay, type TagSchema } from './tags';

describe('tagDisplay', () => {
  it('renders a mandatory tag with a * suffix and default color', () => {
    expect(
      tagDisplay({ label: 'Nom', mandatory: true, conditional: false })
    ).toEqual({
      text: 'Nom *',
      classes: ['fr-tag', 'fr-tag--sm']
    });
  });

  it('renders an optional tag without suffix and default color', () => {
    expect(
      tagDisplay({ label: 'Nom', mandatory: false, conditional: false })
    ).toEqual({
      text: 'Nom',
      classes: ['fr-tag', 'fr-tag--sm']
    });
  });

  it('renders a conditional tag with the [conditionné] suffix and glycine color', () => {
    expect(
      tagDisplay({ label: 'Nom', mandatory: false, conditional: true })
    ).toEqual({
      text: 'Nom [conditionné]',
      classes: ['fr-tag', 'fr-tag--sm', 'fr-tag--purple-glycine']
    });
  });

  it('renders a mandatory conditional tag with both suffixes', () => {
    expect(
      tagDisplay({ label: 'Nom', mandatory: true, conditional: true })
    ).toEqual({
      text: 'Nom * [conditionné]',
      classes: ['fr-tag', 'fr-tag--sm', 'fr-tag--purple-glycine']
    });
  });

  it('handles tags without flags (dossier, identité…)', () => {
    expect(tagDisplay({ label: 'numéro du dossier' })).toEqual({
      text: 'numéro du dossier',
      classes: ['fr-tag', 'fr-tag--sm']
    });
  });
});

describe('tags menu', () => {
  let element: HTMLElement;
  let editor: Editor;

  function setup(tags: TagSchema[]) {
    element = document.createElement('div');
    document.body.appendChild(element);
    editor = createEditor({
      editorElement: element,
      tags,
      buttons: [],
      onChange: () => {}
    });
  }

  function press(key: string) {
    editor.view.dom.dispatchEvent(
      new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true })
    );
  }

  afterEach(() => {
    editor.destroy();
    element.remove();
  });

  it('lists the matching tags after @', async () => {
    setup([{ id: 'dossier_number', label: 'numéro du dossier' }]);

    editor.chain().focus().insertContent('@').run();

    await expect
      .poll(() => element.querySelector('.fr-menu [data-tag-index="0"]'))
      .toHaveTextContent('numéro du dossier');
  });

  it('leaves Enter to the editor when no tag matches', async () => {
    setup([{ id: 'dossier_number', label: 'numéro du dossier' }]);

    editor.chain().focus().insertContent('contact@exemple.fr').run();
    await expect
      .poll(() => element.querySelector('.fr-menu'))
      .toHaveClass('hidden');

    press('Enter');

    expect(editor.getJSON().content).toHaveLength(2);
  });

  it('selects the first tag again when the list shrinks', async () => {
    setup([
      { id: 'nom', label: 'nom' },
      { id: 'nom_usage', label: 'nom d’usage' },
      { id: 'nom_naissance', label: 'nom de naissance' }
    ]);

    editor.chain().focus().insertContent('@nom').run();
    await expect
      .poll(() => element.querySelectorAll('.fr-menu [data-tag-index]'))
      .toHaveLength(3);
    press('ArrowDown');
    press('ArrowDown');

    editor.chain().insertContent(' de n').run();
    await expect
      .poll(() => element.querySelectorAll('.fr-menu [data-tag-index]'))
      .toHaveLength(1);

    expect(
      element.querySelector('.fr-menu [data-tag-index="0"]')
    ).toHaveAttribute('aria-pressed', 'true');
  });
});
