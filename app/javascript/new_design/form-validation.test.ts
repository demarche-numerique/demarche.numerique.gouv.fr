import { afterEach, describe, expect, it } from 'vitest';

import './form-validation';

describe('form-validation', () => {
  afterEach(() => {
    document.body.innerHTML = '';
  });

  function render() {
    document.body.innerHTML = `
      <form data-dsfr-validation>
        <div class="fr-input-group">
          <textarea id="motivation" aria-describedby="motivation-hint" required></textarea>
          <p id="motivation-error" class="fr-error-text hidden">Motivation obligatoire</p>
        </div>
      </form>`;
    return document.getElementById('motivation') as HTMLTextAreaElement;
  }

  it('flags an invalid field with aria-invalid and shows its error', () => {
    const input = render();
    input.checkValidity();

    expect(input.getAttribute('aria-invalid')).toBe('true');
    expect(
      document.getElementById('motivation-error')?.classList
    ).not.toContain('hidden');
    expect(input.getAttribute('aria-describedby')).toBe(
      'motivation-hint motivation-error'
    );
  });

  it('removes aria-invalid once the field is filled', () => {
    const input = render();
    input.checkValidity();
    input.value = 'Pièce manquante';
    input.dispatchEvent(new Event('input', { bubbles: true }));

    expect(input.hasAttribute('aria-invalid')).toBe(false);
    expect(input.getAttribute('aria-describedby')).toBe('motivation-hint');
  });
});
