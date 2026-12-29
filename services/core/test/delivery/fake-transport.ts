import type {
  EmailTransport,
  EmailTransportMessage,
  EmailTransportResult,
  PushTransport,
  PushTransportMessage,
  PushTransportResult,
} from "../../src/delivery/index.js";

/** Deterministic email transport double; no live network calls in unit tests. */
export class FakeEmailTransport implements EmailTransport {
  readonly messages: EmailTransportMessage[] = [];
  failure: Error | undefined;

  async send(message: EmailTransportMessage): Promise<EmailTransportResult> {
    this.messages.push(message);
    if (this.failure !== undefined) {
      throw this.failure;
    }
    return { messageId: `fake-email-${this.messages.length}` };
  }
}

/** Deterministic push transport double; no live network calls in unit tests. */
export class FakePushTransport implements PushTransport {
  readonly messages: PushTransportMessage[] = [];
  failure: Error | undefined;

  async send(message: PushTransportMessage): Promise<PushTransportResult> {
    this.messages.push(message);
    if (this.failure !== undefined) {
      throw this.failure;
    }
    return { messageId: `fake-push-${this.messages.length}` };
  }
}
