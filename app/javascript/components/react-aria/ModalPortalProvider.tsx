import { UNSAFE_PortalProvider } from 'react-aria';
import type { ReactNode, RefObject } from 'react';
import { findOrCreateContainerElement } from 'coldwired/react';

export const getPortalContainer = () =>
  findOrCreateContainerElement('rac-portal') as HTMLElement;

// While a DSFR modal is open the body is pinned (position: fixed, offset by
// the scroll of the page), and react-aria leaves no height to an overlay it
// positions in such a body. An overlay opened from a modal goes in that modal:
// in its body, not right under the dialog, where DSFR takes the click that
// opens it for a click on the backdrop and closes the modal.
export function ModalPortalProvider({
  anchor,
  children
}: {
  anchor: RefObject<Element | null>;
  children: ReactNode;
}) {
  return (
    <UNSAFE_PortalProvider
      getContainer={() =>
        anchor.current?.closest<HTMLElement>(
          'dialog.fr-modal .fr-modal__body'
        ) ?? getPortalContainer()
      }
    >
      {children}
    </UNSAFE_PortalProvider>
  );
}
