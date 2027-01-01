import { randomUUID } from "node:crypto";

import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import {
  accounts,
  confirmedMemories,
  ownerProfiles,
  ownerSessions,
  personalAgents,
  policyRules,
  responseDesigns,
  sessionMessages,
} from "../../src/db/schema.js";
import { HttpError } from "../../src/http/errors.js";
import {
  createRetrievalService,
  type RetrievalService,
} from "../../src/retrieval/index.js";
import { createFriendsTestDatabase, resetFriendsDatabase } from "../friends/helpers.js";
import { TestClock, type FriendsTestDatabase } from "../orchestrator/helpers.js";

let database: FriendsTestDatabase;

beforeAll(async () => {
  database = await createFriendsTestDatabase();
}, 60_000);

afterAll(async () => {
  await database.close();
});

beforeEach(async () => {
  await resetFriendsDatabase(database.db);
});

interface OwnerFixture {
  readonly accountId: string;
  readonly personalAgentId: string;
}

async function createOwner(clock: TestClock, label: string): Promise<OwnerFixture> {
  const now = clock.now();
  const suffix = randomUUID().slice(0, 8);
  const accountId = `acc-${label}-${suffix}`;
  const personalAgentId = `agent-${label}-${suffix}`;
  await database.db.insert(accounts).values({
    id: accountId,
    externalSubjectId: `subject-${suffix}`,
    email: `${label}-${suffix}@example.test`,
    emailVerifiedAt: now,
    ageConfirmedAt: now,
    mfaEnabled: false,
    displayName: `Owner ${label}`,
    status: "active",
    locale: "en-US",
    createdAt: now,
    updatedAt: now,
  });
  await database.db.insert(personalAgents).values({
    id: personalAgentId,
    accountId,
    status: "active",
    createdAt: now,
    updatedAt: now,
  });
  return { accountId, personalAgentId };
}

async function createSession(
  clock: TestClock,
  owner: OwnerFixture,
  values: {
    readonly title?: string;
    readonly status?: "active" | "closed" | "deleted";
  } = {},
): Promise<string> {
  const now = clock.now();
  const id = `session-${randomUUID()}`;
  await database.db.insert(ownerSessions).values({
    id,
    accountId: owner.accountId,
    personalAgentId: owner.personalAgentId,
    title: values.title ?? "Session",
    previewText: "",
    status: values.status ?? "active",
    deletedAt: values.status === "deleted" ? now : null,
    createdAt: now,
    updatedAt: now,
  });
  return id;
}

async function addMessage(
  clock: TestClock,
  owner: OwnerFixture,
  ownerSessionId: string,
  body: string,
  senderKind: "owner" | "personalAgent" = "owner",
): Promise<string> {
  const now = clock.now();
  const id = `msg-${randomUUID()}`;
  await database.db.insert(sessionMessages).values({
    id,
    ownerSessionId,
    senderKind,
    senderAccountId: owner.accountId,
    senderPersonalAgentId: senderKind === "personalAgent" ? owner.personalAgentId : null,
    body,
    createdAt: now,
  });
  return id;
}

function retrieval(): RetrievalService {
  return createRetrievalService({ db: database.db });
}

describe("Retrieval and Session Search session boundary (FEAT-003, NFR-032)", () => {
  it("returns only the current active session and the acting owner's carried data", async () => {
    const clock = new TestClock();
    const ownerA = await createOwner(clock, "a");
    const ownerB = await createOwner(clock, "b");
    const sessionA = await createSession(clock, ownerA, { title: "Mine" });
    const otherSessionA = await createSession(clock, ownerA, { title: "Other mine" });
    const foreignSessionB = await createSession(clock, ownerB, { title: "Foreign" });
    const deletedSessionA = await createSession(clock, ownerA, { status: "deleted" });

    const firstId = await addMessage(clock, ownerA, sessionA, "CURRENT_FIRST owner message");
    clock.advanceSeconds(1);
    const secondId = await addMessage(
      clock,
      ownerA,
      sessionA,
      "CURRENT_SECOND agent message",
      "personalAgent",
    );
    clock.advanceSeconds(1);
    await addMessage(clock, ownerA, otherSessionA, "OTHER_SESSION_SENTINEL");
    await addMessage(clock, ownerB, foreignSessionB, "FOREIGN_SESSION_SENTINEL");
    await addMessage(clock, ownerA, deletedSessionA, "DELETED_SESSION_SENTINEL");

    const now = clock.now();
    await database.db.insert(confirmedMemories).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        sourceOwnerSessionId: sessionA,
        label: "ACTIVE_MEMORY_LABEL",
        detailText: "ACTIVE_MEMORY_DETAIL",
        status: "active",
        confirmedAt: now,
        deletedAt: null,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        label: "DELETED_MEMORY_LABEL",
        detailText: "DELETED_MEMORY_DETAIL",
        status: "deleted",
        confirmedAt: now,
        deletedAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        label: "FOREIGN_MEMORY_LABEL",
        detailText: "FOREIGN_MEMORY_DETAIL",
        status: "active",
        confirmedAt: now,
        deletedAt: null,
        updatedAt: now,
      },
    ]);
    await database.db.insert(ownerProfiles).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        availabilityText: "OWN_PROFILE_AVAILABILITY",
        preferencesText: "OWN_PROFILE_PREFERENCES",
        boundariesText: "OWN_PROFILE_BOUNDARIES",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        availabilityText: "FOREIGN_PROFILE_AVAILABILITY",
        preferencesText: "FOREIGN_PROFILE_PREFERENCES",
        boundariesText: "FOREIGN_PROFILE_BOUNDARIES",
        createdAt: now,
        updatedAt: now,
      },
    ]);
    await database.db.insert(policyRules).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        actionCategory: "messaging",
        scopeType: "allFriends",
        scopeAccountId: null,
        scopeFriendGroupId: null,
        effect: "allow",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        actionCategory: "messaging",
        scopeType: "allFriends",
        scopeAccountId: null,
        scopeFriendGroupId: null,
        effect: "deny",
        createdAt: now,
        updatedAt: now,
      },
    ]);
    await database.db.insert(responseDesigns).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        instructionText: "OWN_RESPONSE_DESIGN",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        instructionText: "FOREIGN_RESPONSE_DESIGN",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const context = await retrieval().getOwnerSessionContext({
      accountId: ownerA.accountId,
      ownerSessionId: sessionA,
      personalAgentId: ownerA.personalAgentId,
    });

    expect(context.session).toMatchObject({
      id: sessionA,
      accountId: ownerA.accountId,
      personalAgentId: ownerA.personalAgentId,
      title: "Mine",
    });
    expect(context.messages.map((message) => message.id)).toEqual([firstId, secondId]);
    expect(context.messages.map((message) => message.body)).toEqual([
      "CURRENT_FIRST owner message",
      "CURRENT_SECOND agent message",
    ]);
    expect(context.messagesTruncated).toBe(false);
    expect(context.confirmedMemories).toHaveLength(1);
    expect(context.confirmedMemories[0]).toMatchObject({
      label: "ACTIVE_MEMORY_LABEL",
      detailText: "ACTIVE_MEMORY_DETAIL",
    });
    expect(context.ownerProfile).toEqual({
      availabilityText: "OWN_PROFILE_AVAILABILITY",
      preferencesText: "OWN_PROFILE_PREFERENCES",
      boundariesText: "OWN_PROFILE_BOUNDARIES",
    });
    expect(context.policyRules).toHaveLength(1);
    expect(context.policyRules[0]).toMatchObject({
      actionCategory: "messaging",
      effect: "allow",
    });
    expect(context.responseDesign).toEqual({ instructionText: "OWN_RESPONSE_DESIGN" });

    const serialized = JSON.stringify(context);
    for (const sentinel of [
      "OTHER_SESSION_SENTINEL",
      "FOREIGN_SESSION_SENTINEL",
      "DELETED_SESSION_SENTINEL",
      "DELETED_MEMORY_LABEL",
      "DELETED_MEMORY_DETAIL",
      "FOREIGN_MEMORY_LABEL",
      "FOREIGN_PROFILE_AVAILABILITY",
      "FOREIGN_RESPONSE_DESIGN",
    ]) {
      expect(serialized).not.toContain(sentinel);
    }
    expect(context.policyRules.some((rule) => rule.effect === "deny")).toBe(false);

    // Another owner's session, deleted session, and mismatched agent are not found.
    const foreign = await retrieval()
      .getOwnerSessionContext({
        accountId: ownerA.accountId,
        ownerSessionId: foreignSessionB,
      })
      .catch((error: unknown) => error);
    expect(foreign).toBeInstanceOf(HttpError);
    expect((foreign as HttpError).status).toBe(404);

    const deleted = await retrieval()
      .getOwnerSessionContext({
        accountId: ownerA.accountId,
        ownerSessionId: deletedSessionA,
      })
      .catch((error: unknown) => error);
    expect(deleted).toBeInstanceOf(HttpError);
    expect((deleted as HttpError).status).toBe(404);

    const mismatchedAgent = await retrieval()
      .getOwnerSessionContext({
        accountId: ownerA.accountId,
        ownerSessionId: sessionA,
        personalAgentId: ownerB.personalAgentId,
      })
      .catch((error: unknown) => error);
    expect(mismatchedAgent).toBeInstanceOf(HttpError);
    expect((mismatchedAgent as HttpError).status).toBe(404);
  });

  it("bounds message retrieval to the latest messages while keeping chronological order", async () => {
    const clock = new TestClock();
    const owner = await createOwner(clock, "bound");
    const sessionId = await createSession(clock, owner);

    for (let index = 1; index <= 5; index += 1) {
      clock.advanceSeconds(1);
      await addMessage(clock, owner, sessionId, `BOUND_MESSAGE_${index}`);
    }

    const context = await retrieval().getOwnerSessionContext({
      accountId: owner.accountId,
      ownerSessionId: sessionId,
      maxMessages: 2,
    });
    expect(context.messages.map((message) => message.body)).toEqual([
      "BOUND_MESSAGE_4",
      "BOUND_MESSAGE_5",
    ]);
    expect(context.messagesTruncated).toBe(true);
  });

  it("searches only the current active session, rejecting deleted or foreign sessions", async () => {
    const clock = new TestClock();
    const ownerA = await createOwner(clock, "search-a");
    const ownerB = await createOwner(clock, "search-b");
    const sessionA = await createSession(clock, ownerA);
    const otherSessionA = await createSession(clock, ownerA);
    const foreignSessionB = await createSession(clock, ownerB);
    const deletedSessionA = await createSession(clock, ownerA, { status: "deleted" });

    await addMessage(clock, ownerA, sessionA, "alpha needle current one");
    clock.advanceSeconds(1);
    await addMessage(clock, ownerA, sessionA, "beta no match");
    clock.advanceSeconds(1);
    await addMessage(clock, ownerA, sessionA, "gamma NEEDLE current two");
    await addMessage(clock, ownerA, otherSessionA, "needle in other session");
    await addMessage(clock, ownerB, foreignSessionB, "needle in foreign session");
    await addMessage(clock, ownerA, deletedSessionA, "needle in deleted session");

    const matches = await retrieval().searchCurrentSession({
      accountId: ownerA.accountId,
      ownerSessionId: sessionA,
      q: "needle",
    });
    expect(matches.map((message) => message.body)).toEqual([
      "alpha needle current one",
      "gamma NEEDLE current two",
    ]);
    const serialized = JSON.stringify(matches);
    expect(serialized).not.toContain("other session");
    expect(serialized).not.toContain("foreign session");
    expect(serialized).not.toContain("deleted session");

    const all = await retrieval().searchCurrentSession({
      accountId: ownerA.accountId,
      ownerSessionId: sessionA,
    });
    expect(all).toHaveLength(3);

    for (const ownerSessionId of [foreignSessionB, deletedSessionA]) {
      const error = await retrieval()
        .searchCurrentSession({ accountId: ownerA.accountId, ownerSessionId })
        .catch((caught: unknown) => caught);
      expect(error).toBeInstanceOf(HttpError);
      expect((error as HttpError).status).toBe(404);
    }
  });
});
