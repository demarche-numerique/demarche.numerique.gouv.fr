import { session } from '@hotwired/turbo';
import * as v from 'valibot';

const Gon = v.optional(
  v.looseObject({
    autosave: v.optional(
      v.looseObject({
        debounce_delay: v.optional(v.number(), 0),
        status_visible_duration: v.optional(v.number(), 0)
      }),
      {}
    ),
    autocomplete: v.optional(
      v.looseObject({
        api_geo_url: v.optional(v.string()),
        api_adresse_url: v.optional(v.string()),
        api_education_url: v.optional(v.string())
      }),
      {}
    ),
    locale: v.optional(v.string(), 'fr'),
    matomo: v.optional(
      v.looseObject({
        cookieDomain: v.optional(v.string()),
        domain: v.optional(v.string()),
        enabled: v.optional(v.boolean(), false),
        host: v.optional(v.string()),
        key: v.nullish(v.union([v.string(), v.number()]))
      }),
      {}
    ),
    sentry: v.optional(
      v.looseObject({
        key: v.nullish(v.string()),
        enabled: v.optional(v.boolean(), false),
        environment: v.nullish(v.string()),
        user: v.optional(v.looseObject({ id: v.string() }), { id: '' }),
        browser: v.optional(v.looseObject({ modern: v.boolean() }), {
          modern: false
        }),
        release: v.nullish(v.string())
      }),
      {}
    ),
    crisp: v.optional(
      v.looseObject({
        websiteId: v.nullish(v.string()),
        enabled: v.optional(v.boolean(), false),
        user: v.optional(
          v.looseObject({
            email: v.string(),
            emailSignature: v.nullish(v.string()),
            segments: v.optional(v.array(v.string()), [])
          }),
          {
            email: '',
            emailSignature: null,
            segments: []
          }
        )
      }),
      {}
    )
  }),
  {}
);
declare const window: Window & typeof globalThis & { gon: unknown };

export function getConfig() {
  return v.parse(Gon, window.gon);
}

export function show(el: Element | null) {
  el?.classList.remove('hidden');
}

export function hide(el: Element | null) {
  el?.classList.add('hidden');
}

export function toggle(el: Element | null, force?: boolean) {
  if (force == undefined) {
    el?.classList.toggle('hidden');
  } else if (force) {
    el?.classList.remove('hidden');
  } else {
    el?.classList.add('hidden');
  }
}

export function toggleExpandIcon(icon: Element | null) {
  icon?.classList.toggle('fr-icon-arrow-down-s-line');
  icon?.classList?.toggle('fr-icon-arrow-up-s-line');
}

export function enable(
  el: HTMLSelectElement | HTMLInputElement | HTMLButtonElement | null
) {
  if (el) {
    el.disabled = false;
  }
}

export function disable(
  el: HTMLSelectElement | HTMLInputElement | HTMLButtonElement | null
) {
  if (el) {
    el.disabled = true;
  }
}

export function hasClass(el: HTMLElement | null, cssClass: string) {
  return el?.classList.contains(cssClass);
}

export function addClass(el: HTMLElement | null, cssClass: string) {
  el?.classList.add(cssClass);
}

export function removeClass(el: HTMLElement | null, cssClass: string) {
  el?.classList.remove(cssClass);
}

export function delegate<E extends Event = Event>(
  eventNames: string,
  selector: string,
  callback: (event: E) => void
): () => void {
  const subscriptions = eventNames
    .split(' ')
    .map((eventName) =>
      delegateEvent(
        document,
        selector,
        eventName,
        callback as (event: Event) => void
      )
    );
  return () => subscriptions.forEach((unsubscribe) => unsubscribe());
}

export class ResponseError extends Error {
  readonly response: Response;
  readonly errors: string[];
  readonly isNetworkError: boolean;

  constructor(response: Response, errors?: string[], isNetworkError = false) {
    super(String(response.statusText || errors?.at(0) || response.status));
    this.response = response;
    this.errors = errors || [];
    this.isNetworkError = isNetworkError;
  }
}

const FETCH_TIMEOUT = 30 * 1000; // 30 sec

// Perform an HTTP request using `fetch` API,
// and handle the result depending on the MIME type.
//
// Usage:
//
// Execute a GET request, and return the response as parsed JSON
// const parsedJson = await httpRequest(url).json();
//
// Execute a POST request with some JSON payload
// const parsedJson = await httpRequest(url, { method: 'POST', json: '{ "foo": 1 }').json();
//
// Execute a GET request, and apply the Turbo stream in the Response
// await httpRequest(url).turbo();
//
export function httpRequest(
  url: string,
  {
    csrf = true,
    timeout = FETCH_TIMEOUT,
    handleAuth = true,
    json,
    ...init
  }: RequestInit & {
    csrf?: boolean;
    json?: unknown;
    timeout?: number | false;
    handleAuth?: boolean;
  } = {}
) {
  const headers = init.headers ? new Headers(init.headers) : new Headers();
  if (csrf) {
    headers.set('x-csrf-token', csrfToken() ?? '');
    headers.set('x-requested-with', 'XMLHttpRequest');
    init.credentials = 'same-origin';
  }
  init.headers = headers;
  init.method = init.method?.toUpperCase() ?? 'GET';

  if (json) {
    headers.set('content-type', 'application/json');
    init.body = JSON.stringify(json);
  }

  if (timeout != false && AbortSignal.timeout && AbortSignal.any) {
    const abortSignal = AbortSignal.timeout(timeout);
    if (init.signal) {
      init.signal = AbortSignal.any([init.signal, abortSignal]);
    } else {
      init.signal = abortSignal;
    }
  }

  const request = async (
    init: RequestInit,
    accept?: string
  ): Promise<Response | null> => {
    if (accept && init.headers instanceof Headers) {
      init.headers.set('accept', accept);
    }

    const response = await fetch(url, init).catch((error) => {
      if (error instanceof TypeError) {
        throw new ResponseError(
          Response.error(),
          [(error as Error).message],
          true
        );
      }
      throw error;
    });

    if (response.ok) {
      return response;
    } else if (
      handleAuth &&
      (response.status == 401 || response.status == 403)
    ) {
      location.reload();
      return null;
    } else {
      const errors = await getResponseErrors(response);
      throw new ResponseError(response, errors);
    }
  };

  return {
    async json<T>(): Promise<T | null> {
      const response = await request(init, 'application/json');
      if (!response) {
        return null;
      }
      if (response.status == 204) {
        return null;
      }
      return response.json();
    },
    async turbo(): Promise<void> {
      const response = await request(init, 'text/vnd.turbo-stream.html');
      if (response && response.status != 204) {
        const stream = await response.text();
        session.renderStreamMessage(stream);
      }
    }
  };
}

const JSONErrorBody = v.looseObject({ errors: v.array(v.string()) });

async function getResponseErrors(response: Response): Promise<string[]> {
  const contentType = response.headers.get('content-type');
  try {
    if (contentType?.match('json')) {
      const json = await response.clone().json();
      const result = v.safeParse(JSONErrorBody, json);
      return result.success ? result.output.errors : [];
    }
    return [];
  } catch {
    return [];
  }
}

export function isNumeric(s: string) {
  const n = parseFloat(s);
  return !isNaN(n) && isFinite(n);
}

export function fire<T>(obj: EventTarget, name: string, data?: T) {
  const event = new CustomEvent(name, {
    bubbles: true,
    cancelable: true,
    detail: data
  });
  obj.dispatchEvent(event);
  return !event.defaultPrevented;
}

export function csrfToken() {
  const meta = document.querySelector<HTMLMetaElement>('meta[name=csrf-token]');
  return meta?.content;
}

function delegateEvent<E extends Event = Event>(
  element: EventTarget,
  selector: string,
  eventType: string,
  handler: (event: E) => void | boolean
): () => void {
  const listener = function (event: Event) {
    let { target } = event;
    while (!!(target instanceof Element) && !target.matches(selector)) {
      target = target.parentNode;
    }
    if (
      target instanceof Element &&
      handler.call(target, event as E) === false
    ) {
      event.preventDefault();
      event.stopPropagation();
    }
  };
  element.addEventListener(eventType, listener);
  return () => element.removeEventListener(eventType, listener);
}
