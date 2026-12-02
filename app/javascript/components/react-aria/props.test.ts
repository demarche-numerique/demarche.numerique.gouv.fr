import * as v from 'valibot';
import { describe, expect, it } from 'vite-plus/test';

import {
  MultipleSelectProps,
  RemoteComboBoxProps,
  SingleSelectProps
} from './props';

describe('react-aria props', () => {
  it('turns strings and [label, value] pairs into items', () => {
    expect(v.parse(SingleSelectProps, { items: ['Paris'] }).items).toEqual([
      { label: 'Paris', value: 'Paris' }
    ]);
    expect(v.parse(SingleSelectProps, { items: [['Lyon', 69]] }).items).toEqual(
      [{ label: 'Lyon', value: '69' }]
    );
  });

  it('fills in defaults', () => {
    expect(v.parse(SingleSelectProps, {}).value).toEqual('');
    expect(v.parse(SingleSelectProps, { value: null }).value).toBeNull();
    expect(v.parse(MultipleSelectProps, {}).value).toEqual([]);
    expect(v.parse(RemoteComboBoxProps, {}).usePost).toBe(false);
  });

  it('rejects unknown props', () => {
    expect(() => v.parse(SingleSelectProps, { unknown: 'x' })).toThrow();
  });
});
