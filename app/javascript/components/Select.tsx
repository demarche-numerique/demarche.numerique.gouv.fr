import {
  Select as AriaSelect,
  Autocomplete,
  SelectValue,
  Button,
  Label,
  Text,
  Popover,
  Virtualizer,
  ListLayout,
  ListBoxSection,
  Collection,
  Header,
  ButtonContext,
  useFilter,
  useLocale,
  useSlottedContext
} from 'react-aria-components';
import type {
  SelectProps as AriaSelectProps,
  AutocompleteProps,
  ListBoxItemProps
} from 'react-aria-components';
import {
  useState,
  useMemo,
  useRef,
  useCallback,
  useId,
  useEffect,
  type Key
} from 'react';
import { flushSync } from 'react-dom';
import * as v from 'valibot';
import { Plural, useLingui } from '@lingui/react/macro';

import './react-aria/components/Select.css';
import { SearchField } from './react-aria/components/SearchField';
import {
  DropdownListBox as SelectListBox,
  DropdownItem as SelectItem,
  DropdownItemContent
} from './react-aria/components/ListBox';
import {
  type Item,
  type ParsedSelectProps,
  SingleSelectProps,
  MultipleSelectProps
} from './react-aria/props';
import { TagGroup } from './react-aria/components/TagGroup';
import { dataAttributes } from './react-aria/hooks';
import { ModalPortalProvider } from './react-aria/ModalPortalProvider';
import { announce, isAppleDevice } from './react-aria/announce';

type SelectionMode = 'single' | 'multiple';
type SelectProps<M extends SelectionMode = 'single'> = AriaSelectProps<
  Item,
  M
> &
  ParsedSelectProps & {
    value: M extends 'single' ? string | null : string[];
  };
type AutocompleteFilter = NonNullable<AutocompleteProps<Item>['filter']>;
type OptionElementProps = Parameters<
  NonNullable<ListBoxItemProps['render']>
>[0];

function Select<M extends SelectionMode = 'single'>({
  items,
  sections,
  label,
  description,
  triggerId,
  labelId,
  ariaLabelledbyPrefix,
  alwaysShowKey,
  emptyHint,
  searchPlaceholder,
  selectedLabels,
  id: _id, // discarded so that AriaSelect does not put it on a hidden <select>
  ...props
}: SelectProps<M>) {
  const { t } = useLingui();
  const selectRef = useRef<HTMLDivElement>(null);
  const { contains } = useFilter({ sensitivity: 'base', numeric: true });
  const { locale } = useLocale();
  const containsTypedAccents = useMemo(
    () => typedAccentsMatcher(locale),
    [locale]
  );
  const filter = useCallback<AutocompleteFilter>(
    (textValue, inputValue, node) => {
      if (alwaysShowKey && node.value?.value == alwaysShowKey) {
        return true;
      }
      return (
        contains(textValue, inputValue) &&
        (!hasAccents(inputValue) || containsTypedAccents(textValue, inputValue))
      );
    },
    [contains, containsTypedAccents, alwaysShowKey]
  );

  if (!items && !sections) {
    throw new Error('Select must be provided with either items or sections');
  }

  if (!props['aria-label'] && labelId) {
    props['aria-labelledby'] = [ariaLabelledbyPrefix, labelId]
      .filter(Boolean)
      .join(' ');
  }

  return (
    <AriaSelect {...props} ref={selectRef}>
      {label ? (
        <Label className="fr-label">
          {label}
          {description ? (
            <Text slot="description" className="fr-hint-text">
              {description}
            </Text>
          ) : null}
        </Label>
      ) : null}
      {props.selectionMode == 'single' ? (
        <Button id={triggerId} className="fr-select" translate="no">
          <SelectValue />
        </Button>
      ) : (
        <MultipleSelectValue
          triggerId={triggerId}
          emptyHint={emptyHint}
          selectedLabels={selectedLabels}
        />
      )}
      <ModalPortalProvider anchor={selectRef}>
        <Popover
          className="react-aria-Popover select-popover"
          style={{ display: 'flex', flexDirection: 'column' }}
        >
          <Autocomplete<Item> filter={filter}>
            <SearchField
              autoFocus
              aria-label={labelId ? undefined : t`Rechercher dans la liste`}
              aria-labelledby={labelId}
              placeholder={searchPlaceholder ?? t`Rechercher`}
              style={{ margin: 4 }}
            />
            <Virtualizer layout={ListLayout}>
              <SelectListBox items={sections ? undefined : items}>
                {sections ? (
                  <Collection items={sections}>
                    {(section) => (
                      // Section keys share the collection with item keys, and a
                      // key collision sends react-aria's filter into infinite
                      // recursion. Item values are strings, so a numeric key
                      // can never collide with one.
                      <ListBoxSection id={sections.indexOf(section)}>
                        <Header className="dropdown-section-header">
                          {section.label}
                        </Header>
                        <Collection items={section.items}>
                          {selectOption}
                        </Collection>
                      </ListBoxSection>
                    )}
                  </Collection>
                ) : (
                  selectOption
                )}
              </SelectListBox>
            </Virtualizer>
          </Autocomplete>
        </Popover>
      </ModalPortalProvider>
    </AriaSelect>
  );
}

// The render function must return the item element itself (the collection
// reads its `id`), so this is a function, not a component. `textValue` is what
// the search filter and typeahead match; it is derived from string children
// only, hence explicit here where the children are not a string.
function selectOption(item: Item) {
  const label = item.mandatory ? `${item.label} *` : item.label;
  return (
    <SelectItem id={item.value} textValue={label} render={checkedOption}>
      {({ isFocused, isSelected }) => (
        <>
          <FocusedOptionAnnouncement
            isFocused={isFocused}
            isSelected={isSelected}
            label={label}
          />
          <DropdownItemContent
            icon={item.icon}
            label={label}
            description={item.description}
          />
        </>
      )}
    </SelectItem>
  );
}

// NVDA does not announce aria-selected on an option (nvaccess/nvda#17639)
function checkedOption(props: OptionElementProps) {
  if ('href' in props) {
    return <a {...props} />;
  }
  const { 'aria-selected': selected, ...optionProps } = props;
  return <div {...optionProps} aria-checked={selected} />;
}

// The search field keeps the focus and points at the option with
// aria-activedescendant, which VoiceOver does not follow. react-aria works
// around it in ComboBox with a live region, but not in Autocomplete
// (adobe/react-spectrum#10326).
function FocusedOptionAnnouncement({
  isFocused,
  isSelected,
  label
}: {
  isFocused: boolean;
  isSelected: boolean;
  label: string;
}) {
  const { t } = useLingui();
  const message = isSelected ? t`${label}, sélectionné` : label;
  useEffect(() => {
    if (isFocused && isAppleDevice()) {
      announce(message);
    }
  }, [isFocused, message]);
  return null;
}

function hasAccents(text: string) {
  // NFD splits "é" into "e" + a combining accent, which \p{M} matches
  return /\p{M}/u.test(text.normalize('NFD'));
}

// French often writes capitals without their accent ("ECOLE")
function isUnaccentedCapital(letter: string) {
  return letter != letter.toLowerCase() && !hasAccents(letter);
}

function typedAccentsMatcher(locale: string) {
  const sameBaseLetter = new Intl.Collator(locale, { sensitivity: 'base' });
  const sameAccent = new Intl.Collator(locale, { sensitivity: 'accent' });

  function letterMatches(labelLetter: string, typedLetter: string) {
    if (sameBaseLetter.compare(labelLetter, typedLetter) != 0) {
      return false;
    }
    if (!hasAccents(typedLetter) || isUnaccentedCapital(labelLetter)) {
      return true;
    }
    return sameAccent.compare(labelLetter, typedLetter) == 0;
  }

  return (label: string, typed: string) => {
    const labelLetters = Array.from(label.normalize('NFC'));
    const typedLetters = Array.from(typed.normalize('NFC'));
    const lastStart = labelLetters.length - typedLetters.length;
    for (let start = 0; start <= lastStart; start++) {
      const candidate = labelLetters.slice(start, start + typedLetters.length);
      if (
        candidate.every((letter, i) => letterMatches(letter, typedLetters[i]))
      ) {
        return true;
      }
    }
    return false;
  };
}

function selectedLabel(count: number, labels?: { one: string; other: string }) {
  if (!labels || count == 0) {
    return null;
  }
  return count == 1 ? labels.one : labels.other.replace('#', String(count));
}

function MultipleSelectValue({
  triggerId,
  emptyHint,
  selectedLabels
}: {
  triggerId?: string;
  emptyHint?: string;
  selectedLabels?: { one: string; other: string };
}) {
  const selectButtonRef = useRef<HTMLButtonElement>(null);
  const { t } = useLingui();
  const valueId = useId();
  const buttonContext = useSlottedContext(ButtonContext);
  const describedBy = [buttonContext?.['aria-describedby'], valueId]
    .filter(Boolean)
    .join(' ');
  return (
    <SelectValue<Item>>
      {({ selectedItems, state, defaultChildren }) => (
        <>
          <Button
            id={triggerId}
            className="fr-select"
            ref={selectButtonRef}
            aria-describedby={describedBy}
            translate="no"
          >
            <span
              id={valueId}
              className="react-aria-SelectValue"
              data-placeholder
            >
              {selectedLabel(selectedItems.length, selectedLabels) ?? (
                <Plural
                  value={selectedItems.length}
                  _0={defaultChildren}
                  one="1 choix sélectionné"
                  other="# choix sélectionnés"
                />
              )}
            </span>
          </Button>
          {selectedItems.length === 0 && emptyHint ? (
            <p className="select-empty-hint fr-text--sm fr-text-mention--grey fr-mt-1w fr-mb-0">
              {emptyHint}
            </p>
          ) : (
            <TagGroup
              items={selectedItems.filter((item) => item != null)}
              onRemove={(value) => {
                if (Array.isArray(state.value)) {
                  state.setValue(state.value.filter((k) => k !== value));
                }
              }}
              fallbackFocusRef={selectButtonRef}
              aria-label={t`Sélection`}
            />
          )}
        </>
      )}
    </SelectValue>
  );
}

export function SingleSelect(maybeProps: SingleSelectProps) {
  const {
    value: initialValue,
    className,
    data,
    ...props
  } = useMemo(() => v.parse(SingleSelectProps, maybeProps), [maybeProps]);
  const [value, setValue] = useState<string | null>(() => initialValue);
  const changeDispatchRef = useRef<HTMLInputElement>(null);

  const dispatchChange = () => {
    changeDispatchRef.current?.dispatchEvent(
      new Event('change', { bubbles: true })
    );
  };

  const onChange = (key: Key | null) => {
    flushSync(() => {
      setValue(key ? String(key) : null);
    });
    dispatchChange();
  };

  return (
    <>
      <Select
        className={`fr-ds-select_single react-aria-Select ${className ?? ''}`}
        selectionMode="single"
        value={value}
        onChange={onChange}
        {...props}
      />
      {/* The form value travels in react-aria's hidden <select>. This input only carries
          the change event, so it mirrors the value and takes the `data` attributes for the
          Stimulus controllers listening to it (autosubmit, enable-submit-if-filled). */}
      <input
        ref={changeDispatchRef}
        type="hidden"
        value={value ?? ''}
        {...dataAttributes(data)}
      />
    </>
  );
}

export function MultipleSelect(maybeProps: MultipleSelectProps) {
  const {
    value: initialValue,
    className,
    name,
    ...props
  } = useMemo(() => v.parse(MultipleSelectProps, maybeProps), [maybeProps]);
  const [value, setValue] = useState<string[]>(() => initialValue);
  const changeDispatchRef = useRef<HTMLInputElement>(null);

  const dispatchChange = () => {
    changeDispatchRef.current?.dispatchEvent(
      new Event('change', { bubbles: true })
    );
  };

  const onChange = (keys: Key[]) => {
    flushSync(() => {
      setValue(keys.map(String));
    });
    dispatchChange();
  };

  // `name` is destructured out above so the `{...props}` spread no longer carries
  // it into <Select>. Otherwise react-aria's hidden <select multiple> picks up the
  // name and the browser submits its selected options in DOM (collection) order —
  // losing the user's selection order. The explicit hidden inputs below carry the
  // form value in selection order instead.
  return (
    <>
      <Select
        className={`fr-ds-select_multiple react-aria-Select ${className ?? ''}`}
        selectionMode="multiple"
        value={value}
        onChange={onChange}
        {...props}
      />
      {value.length === 0 ? (
        <input ref={changeDispatchRef} type="hidden" name={name} value="" />
      ) : (
        value.map((key, i) => (
          <input
            key={key}
            ref={i === 0 ? changeDispatchRef : undefined}
            type="hidden"
            name={name}
            value={key}
          />
        ))
      )}
    </>
  );
}
