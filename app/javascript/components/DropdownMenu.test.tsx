import './process-env-shim';
import '@gouvfr/dsfr/dist/core/core.min.css';
import { suite, test, expect, beforeEach, afterEach, vi } from 'vite-plus/test';
import { userEvent, page } from 'vite-plus/test/browser/context';
import type { Root } from 'react-dom/client';
import { createAppRoot } from '../test/react';
import DropdownMenu from './DropdownMenu';

const props = {
  id: 'types',
  sections: [
    {
      label: 'Structure',
      items: [{ label: 'Titre de section', value: 'header_section' }]
    },
    {
      label: 'Standard',
      items: [
        { label: 'Texte court', value: 'text' },
        { label: 'Pièce à joindre', value: 'piece_justificative' },
        { label: 'Bloc répétable', value: 'repetition' }
      ]
    }
  ],
  name: 'type_de_champ[type_champ]',
  searchLabel: 'Rechercher un type de champ',
  searchPlaceholder: 'Rechercher',
  emptyLabel: 'Aucun type de champ ne correspond'
};

// a button of the menu in its form, as the server renders them
function place(label: string, data: Record<string, string> = {}) {
  const form = document.createElement('form');
  const field = document.createElement('input');
  const button = document.createElement('button');

  field.type = 'hidden';
  field.name = props.name;
  button.type = 'button';
  button.textContent = label;
  button.dataset.dropdownMenu = props.id;
  button.setAttribute('aria-expanded', 'false');
  Object.assign(button.dataset, data);
  form.append(field, button);

  return { form, field, button };
}

suite('DropdownMenu', () => {
  let container: HTMLDivElement;
  let editor: HTMLDivElement;
  let root: Root;
  let submitted: string[];

  beforeEach(() => {
    editor = document.createElement('div');
    container = document.createElement('div');
    document.body.append(editor, container);
    root = createAppRoot(container);
    submitted = [];
  });

  afterEach(() => {
    root.unmount();
    container.remove();
    editor.remove();
    vi.restoreAllMocks();
  });

  function render(...places: ReturnType<typeof place>[]) {
    for (const { form, field } of places) {
      form.addEventListener('submit', (event) => {
        event.preventDefault();
        submitted.push(
          `${places.findIndex((it) => it.form == form)}:${field.value}`
        );
      });
      editor.append(form);
    }
    root.render(<DropdownMenu {...props} />);
  }

  const item = (name: string) => page.getByRole('menuitem', { name });

  test('opens under the button pressed, filters its types and adds the one picked to its place', async () => {
    const first = place('Ajouter un champ');
    const second = place('Ajouter après');
    render(first, second);

    await userEvent.click(page.getByRole('button', { name: 'Ajouter après' }));
    await expect.element(item('Texte court')).toBeVisible();
    await expect.element(item('Bloc répétable')).toBeVisible();
    expect(second.button.getAttribute('aria-expanded')).toBe('true');
    expect(first.button.getAttribute('aria-expanded')).toBe('false');

    const search = page.getByRole('searchbox', {
      name: 'Rechercher un type de champ'
    });
    await expect.element(search).toHaveFocus();
    await userEvent.type(search, 'piece');
    await expect.element(item('Pièce à joindre')).toBeVisible();
    expect(item('Texte court').query()).toBeNull();

    await userEvent.keyboard('{ArrowDown}{Enter}');
    await expect.poll(() => submitted).toEqual(['1:piece_justificative']);
    await expect.poll(() => item('Pièce à joindre').query()).toBeNull();
    expect(second.button.getAttribute('aria-expanded')).toBe('false');
  });

  test('leaves the buttons of another menu alone', async () => {
    const other = place('Autre menu');
    other.button.dataset.dropdownMenu = 'other';
    render(other, place('Ajouter un champ'));

    await userEvent.click(page.getByRole('button', { name: 'Autre menu' }));
    await userEvent.click(
      page.getByRole('button', { name: 'Ajouter un champ' })
    );
    await expect.element(item('Texte court')).toBeVisible();
    expect(other.button.getAttribute('aria-expanded')).toBe('false');
  });

  test('says so when no type matches, and gives the focus back once left', async () => {
    const only = place('Ajouter un champ');
    render(only);

    only.button.focus();
    await userEvent.keyboard('{ArrowDown}');
    const search = page.getByRole('searchbox');
    await userEvent.type(search, 'zzz');
    await expect
      .element(page.getByText('Aucun type de champ ne correspond'))
      .toBeVisible();

    await userEvent.keyboard('{Escape}{Escape}');
    await expect.poll(() => page.getByRole('searchbox').query()).toBeNull();
    expect(document.activeElement).toBe(only.button);
    expect(submitted).toEqual([]);
  });

  test('opens above a button low in the page, the search next to it, and stays there as the search shortens it', async () => {
    const low = place('Ajouter en bas');
    // room for a match under the button, not for the whole menu
    low.form.style.marginTop = `${window.innerHeight - 190}px`;
    render(low);

    const placement = () =>
      document.querySelector<HTMLElement>('.dropdown-menu-popover')?.dataset
        .placement;

    await userEvent.click(page.getByRole('button', { name: 'Ajouter en bas' }));
    await expect.element(item('Texte court')).toBeVisible();
    await expect.poll(placement).toBe('top');

    // the search next to the button, under the types
    const search = page.getByRole('searchbox');
    const gap = () =>
      low.button.getBoundingClientRect().top -
      search.element().getBoundingClientRect().bottom;
    await expect.poll(() => gap() >= 0 && gap() < 24).toBe(true);
    expect(
      item('Texte court').element().getBoundingClientRect().bottom
    ).toBeLessThan(search.element().getBoundingClientRect().top);
    // once it is done sliding in
    const settled = async () => {
      const popover = document.querySelector('.dropdown-menu-popover')!;
      await Promise.all(popover.getAnimations().map((it) => it.finished));
      return Math.round(gap());
    };
    const opened = await settled();

    await userEvent.type(search, 'piece');
    await expect.poll(() => item('Texte court').query()).toBeNull();
    await expect.element(item('Pièce à joindre')).toBeVisible();
    // above still, the search where it was
    await expect.poll(placement).toBe('top');
    await expect.poll(settled).toBe(opened);
  });

  test('leaves out the items a button hides, and disables the ones it says', async () => {
    const inRepetition = place('Dans le bloc', {
      dropdownMenuHidden: 'repetition unknown'
    });
    const deep = place('Sous le niveau 3', {
      dropdownMenuDisabled: 'header_section'
    });
    render(inRepetition, deep);

    await userEvent.click(page.getByRole('button', { name: 'Dans le bloc' }));
    await expect.element(item('Texte court')).toBeVisible();
    expect(item('Bloc répétable').query()).toBeNull();
    await expect
      .element(item('Titre de section'))
      .not.toHaveAttribute('aria-disabled', 'true');
    await userEvent.keyboard('{Escape}');
    await expect.poll(() => item('Texte court').query()).toBeNull();

    await userEvent.click(
      page.getByRole('button', { name: 'Sous le niveau 3' })
    );
    await expect.element(item('Bloc répétable')).toBeVisible();
    await expect
      .element(item('Titre de section'))
      .toHaveAttribute('aria-disabled', 'true');
  });
});
