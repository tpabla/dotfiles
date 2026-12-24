# Clean Architecture: deeper material

**[Book]** marks ideas from Robert C. Martin's *Clean Architecture*, restated. **[Practice]** marks common guidance that the book covers lightly or not at all.

## SOLID, as the book means it [Book]

- **Single responsibility** is about people, not size. A module should answer to one *actor*, a group that asks for changes. If finance and HR both need `calculatePay`, a change for one can break the other. It does not mean "do one thing".
- **Open/closed:** arrange dependencies so new behavior is new code, and changes in details can't reach the rules.
- **Liskov substitution** applies to any interface, including REST APIs. One implementation that needs an `if` for its quirks spreads that `if` everywhere.
- **Interface segregation:** don't depend on things you don't use. That includes frameworks that drag in others.
- **Dependency inversion:** avoid depending on *volatile* concrete things. Stable ones, like the standard library's string type, are fine.

## Policy and level [Book]

A rule's level is its distance from input and output. High-level policy changes rarely and for important reasons; low-level detail changes often. Lower levels should plug in to higher ones.

## Screaming architecture [Book]

The top folders should say what the system is for (`orders`, `billing`), not which framework it uses (`controllers`, `models`).

## Humble objects [Book]

Where something is hard to test, split it in two. The hard part becomes so simple it needs little testing, and the logic moves to the easy part:

| Humble, hard to test | Testable |
|---|---|
| view | presenter, which prepares every string and flag |
| SQL in the repository implementation | interactor, using a fake repository |
| queue or HTTP listener | the handler that turns a message into input |

## Partial boundaries [Book]

Cheaper than a full boundary, and each can wear away if nobody guards it:

- Do all the separation but ship it as one component.
- Use an interface in one direction only (Strategy).
- Put a facade in front, accepting that callers still depend on what's behind it.

## Accidental duplication [Book]

Two pieces of code are true duplicates only if they always change together. Similar screens, or a row that looks like a response, usually don't.

## Choosing components [Book]

What to group:

- **Common closure:** things that change together, for the same reason, go together.
- **Common reuse:** don't force users to depend on things they don't need.
- **Reuse/release equivalence:** what is reused together must be versioned and released together.

These pull against each other. Early projects favour closure; widely reused ones move towards the others.

How groups may depend on each other:

- **No cycles.** Break one with an inverted interface or a new component.
- **Depend towards stability.** Instability `I = outgoing / (incoming + outgoing)`; it should fall along each dependency.
- **Stable things should be abstract**, or they become rigid. With `A` as the share of abstract types, distance from the ideal is `D = |A + I - 1|`. Use it to spot outliers, not as a target.

## Services are not an architecture [Book]

Splitting a system into services doesn't decouple it. Services sharing a data format change together, and a feature that cuts across all of them touches every one. Boundaries run *through* services. Start with boundaries in the source, and turn one into a deployable or a service only when there's a need.

## Frameworks [Book]

A framework asks you to commit to it and commits nothing back. Keep it in the outer layers. Don't derive entities from its base classes or put its annotations on them.

## Enforcing boundaries

- The book's guest chapter by Simon Brown points out that a layered diagram means little if every type is public. Let the compiler enforce it: Go `internal/`, package-private types, separate modules. [Book]
- Where the compiler can't, add an import rule to CI, such as depguard, dependency-cruiser or ArchUnit. [Practice]

## Transactions [Practice]

The interactor knows *what* must succeed together; the database knows *how*. Don't pass `*sql.Tx` through the core. Options, simplest first:

1. **One repository method saves the whole aggregate** (an entity and the parts it owns). Usually enough.
2. **A unit of work** the core owns:

   ```go
   type UnitOfWork interface {
   	Do(ctx context.Context, fn func(Repositories) error) error
   }
   ```

3. **An outbox** when a message must be sent if and only if the data is saved: store the message in the same transaction and send it afterwards. Never call an outside service inside a database transaction.

## Rules the core can't guarantee alone [Practice]

"This room isn't booked twice" can pass the interactor's check for two people at once. Keep the check for a clear message, and add a database constraint or a version check for safety. The repository turns that violation into a core error such as `ErrRoomTaken`.

## Reads [Practice]

Lists, searches and reports often have no rules. Loading full entities for them is slow and gains nothing. A separate read interface that returns plain view data is fine, as long as writes still go through entities.

## Aggregates [Practice, from domain-driven design]

One repository per aggregate root, not per table. `Order` owns its lines, so there is an `Orders` repository and no `OrderLines` one. Refer to other aggregates by ID.

## Time, randomness and IDs [Practice]

Pass them in as values, or inject a small `Clock` or ID generator. Rules that read the clock themselves can't be tested reliably.

## Errors [Practice]

The core defines errors by meaning. The controller maps them to status codes in one place. Unknown errors become a 500 with a logged cause and nothing internal in the response.

## Fair criticism [Practice]

- Applied everywhere, it produces pass-through layers and mapping code with no rules inside.
- "We might change databases" is rarely the real benefit. Fast tests and readable rules are.
- Hexagonal and onion architecture are the same idea with other names: ports are the core's interfaces, adapters are the implementations.
