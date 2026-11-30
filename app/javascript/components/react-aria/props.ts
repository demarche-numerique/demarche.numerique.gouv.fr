import type { ReactNode } from 'react';
import * as v from 'valibot';

import type { Loader } from './hooks';

export const Item = v.strictObject({
  id: v.optional(v.string()),
  label: v.string(),
  value: v.string(),
  data: v.optional(v.any()),
  mandatory: v.optional(v.boolean()),
  icon: v.optional(v.string()),
  description: v.optional(v.string())
});
export type Item = v.InferOutput<typeof Item>;

// Server-rendered items may also be plain strings or [label, value] pairs.
const ItemsSchema = v.array(
  v.union([
    Item,
    v.pipe(
      v.string(),
      v.transform((label): Item => ({ label, value: label }))
    ),
    v.pipe(
      v.strictTuple([v.string(), v.union([v.string(), v.number()])]),
      v.transform(([label, value]): Item => ({ label, value: String(value) }))
    )
  ])
);

export const Section = v.strictObject({
  id: v.optional(v.string()),
  label: v.string(),
  items: ItemsSchema
});
export type Section = v.InferOutput<typeof Section>;

const BaseEntries = {
  id: v.string(),
  className: v.string(),
  name: v.string(),
  label: v.string(),
  labelId: v.string(),
  ariaLabelledbyPrefix: v.string(),
  description: v.string(),
  placeholder: v.string(),
  isRequired: v.boolean(),
  isDisabled: v.boolean(),
  'aria-label': v.string(),
  'aria-labelledby': v.string(),
  'aria-describedby': v.string(),
  items: ItemsSchema,
  data: v.record(v.string(), v.string())
};

const ComboBoxEntries = {
  ...BaseEntries,
  inputId: v.string(),
  formValue: v.picklist(['text', 'key']),
  form: v.string()
};

export const MultiComboBoxProps = v.partial(
  v.strictObject({
    ...ComboBoxEntries,
    selectedKeys: v.array(v.string()),
    allowsCustomValue: v.boolean(),
    valueSeparator: v.union([v.string(), v.literal(false)])
  })
);
export type MultiComboBoxProps = v.InferInput<typeof MultiComboBoxProps>;

// Fields with a default stay out of v.partial, which would drop the default.
export const RemoteComboBoxProps = v.strictObject({
  ...v.partial(
    v.strictObject({
      ...ComboBoxEntries,
      selectedKey: v.nullable(v.string()),
      minimumInputLength: v.number(),
      limit: v.number(),
      debounce: v.number(),
      coerce: v.picklist(['Default', 'AnnuaireEducation']),
      translations: v.record(v.string(), v.string())
    })
  ).entries,
  usePost: v.optional(v.boolean(), false)
});
export type RemoteComboBoxProps = v.InferInput<typeof RemoteComboBoxProps> & {
  children?: ReactNode;
  loader: Loader | string;
  onChange?: (item: Item | null) => void;
};

const SelectProps = v.partial(
  v.strictObject({
    ...BaseEntries,
    sections: v.array(Section),
    triggerId: v.string(),
    alwaysShowKey: v.string(),
    disabledKeys: v.array(v.string()),
    emptyHint: v.string(),
    searchPlaceholder: v.string(),
    selectedLabels: v.strictObject({ one: v.string(), other: v.string() })
  })
);
export type ParsedSelectProps = v.InferOutput<typeof SelectProps>;

export const SingleSelectProps = v.strictObject({
  ...SelectProps.entries,
  value: v.optional(v.nullable(v.string()), '')
});
export type SingleSelectProps = v.InferInput<typeof SingleSelectProps>;

export const MultipleSelectProps = v.strictObject({
  ...SelectProps.entries,
  value: v.optional(v.array(v.string()), [])
});
export type MultipleSelectProps = v.InferInput<typeof MultipleSelectProps>;
