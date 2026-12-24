---
name: clean-architecture
description: Design, place, review and test code by Clean Architecture, covering entities, use cases (interactors), repositories, controllers, presenters and the dependency rule. Use when deciding where logic or a file belongs, designing a feature's layers or interfaces, reviewing a diff or PR for how its structs, classes, interfaces and DTOs are shaped, finding leaked business rules or over-engineered patterns, choosing what to test at which layer, or when the user mentions clean architecture, interactors, use cases, entities, repositories, ports and adapters, hexagonal or onion architecture.
user_invocable: true
---

# Clean Architecture

The aim is software that stays cheap to change. Business rules must not depend on details such as the database, web framework or UI, so those can change, or be decided late, without touching the rules.

## The one rule

**Source code dependencies point inward, towards the business rules.** Nothing inside names anything outside: no type, function, error or data format. At run time calls go both ways; an interface owned by the inner side is what lets them.

| Layer, inside out | Holds | Must not know about |
|---|---|---|
| **Entities** | rules true for the business whatever the app | use cases, storage, HTTP |
| **Use cases** (interactors) | the steps of one thing the app does, and the interfaces it needs | SQL, HTTP, JSON, frameworks |
| **Adapters** | controllers, presenters, repository implementations: translation only | business decisions |
| **Details** | database, web framework, UI, third-party APIs | |

Four layers is typical, not required. The dependency rule is the part that matters.

`main` (the composition root) sits outside everything. It builds the concrete objects and injects them through constructors. Only `main` knows every implementation.

## Where does this belong?

Ask in order and stop at the first yes:

1. **Would the rule hold if the business ran on paper?** Entity, or a value object if it has no identity (`Money`, `Email`, `DateRange`).
2. **Is it a step, a check across several entities, or a rule only this app has?** Interactor.
3. **Is it translating a format?** Adapter.
   - from a request, or to a status code: controller
   - to what a screen shows (formatted dates, labels, flags): presenter
   - to and from stored rows: repository implementation
4. **Is it choosing or building an implementation?** `main`.

Things that are often misplaced:

- **Repositories are not entities.** They load and save entities. The interface belongs to the use cases, the implementation to the adapters.
- **Rows, ORM models and request bodies are not entities.** They share a shape by accident and change for different reasons.
- **"May this user see this order?"** is an interactor's or entity's rule. "Is the token valid?" is the web layer's.
- **A rule inside a query**, such as `FindOrdersEligibleForFreeShipping`, has left the core. Accept it only for speed, and say so in a comment.

## Shape

```go
// Core
type Orders interface { // the interface says what the use case needs, not what a database offers
	Save(ctx context.Context, order Order) error
}

type PlaceOrder struct{ orders Orders }

func NewPlaceOrder(orders Orders) PlaceOrder { return PlaceOrder{orders: orders} }

func (p PlaceOrder) Execute(ctx context.Context, in PlaceOrderInput) (PlaceOrderOutput, error) {
	order, err := NewOrder(in.CustomerID, in.Items) // the entity applies its own rules
	if err != nil {
		return PlaceOrderOutput{}, err
	}
	if err := p.orders.Save(ctx, order); err != nil {
		return PlaceOrderOutput{}, err
	}
	return PlaceOrderOutput{OrderID: order.ID()}, nil
}
```

- **Inputs and outputs are plain data** in the form the inner side wants. Don't pass request objects or rows in. Don't return entities out: callers start depending on them, and a change to a rule then breaks a screen.
- **Each rule has one home in the core.** Two forms do that equally well: private fields changed only through methods, or plain data with pure functions beside it. Follow the codebase. Prefer plain data and functions for calculations; prefer methods when state changes over time and a bad change does harm.
- **Function over form.** A type earns its place by protecting a rule, marking a real boundary or removing repetition. "The pattern has one" isn't a reason.
- **Repositories speak the domain's language** (`FindOpenByCustomer`), return entities, and turn storage errors into the core's own (`ErrOrderNotFound`, not `sql.ErrNoRows`).
- **Keep interfaces small**, one per need, defined where they are used.
- **Returning a value is fine.** The book has interactors call a presenter through an output interface. Do that only when one use case has several very different presentations.

## Testing

| Test | How | How many | Proves |
|---|---|---|---|
| Entities, interactors | in memory, no mocks of entities | most | the rules, in every case |
| Repository implementations | real database | some | the SQL keeps the interface's promises |
| Controllers | real router and interactor, in-memory repository | some | the translation |
| End to end | whole stack | a few journeys | it's all connected |

- Prefer small handwritten fakes that record input over mocks that verify exact calls.
- Run one shared set of tests against both the in-memory and the real repository, so the fake can't drift.
- A controller test checks the interactor's input and the response. What reaches the repository is the interactor's test.
- Fake the interactor only for results that are hard to cause, such as "the database is down".
- Tests are the outermost layer. Tests that mirror the code class by class make every refactor expensive, so test through use cases where you can.
- More end-to-end tests are right when there are few rules, or when the risk is in the integration, as with payments.

## How much of it to use

Boundaries cost effort to build and to read. Match them to the rules being protected:

- **Real rules, long life, or several ways in:** all of it.
- **Simple create-and-read:** a controller and a repository are enough. Skip the pass-through interactor until there's a rule to put in it.
- **Scripts and prototypes:** keep the rules in pure functions and stop there.

Always keep data access behind a repository, however small the app. When unsure about any other boundary, put the code on the correct side and leave the interface out until something needs it.

Don't merge two things only because they look alike today. If different people ask for changes to them, they'll diverge, and the shared version will fill up with flags.

## Working with this skill

**Designing a feature**

1. List the use cases as verbs (`PlaceOrder`, `RefundOrder`), then the rules each one needs.
2. Say which layer each rule lives in and why, using the questions above.
3. Stub the outer shell: routes, handler and use case signatures, interfaces, empty bodies.
4. List the test cases, as a truth table where inputs combine, and get approval. Then write them and see them fail.
5. Stop and confirm file locations, names, signatures and callers. Follow the repo's existing layout and names over anything here.
6. Implement only after that. Then run the object review below on your own diff before showing it.

**Reviewing a diff**

Read [references/object-review.md](references/object-review.md) and follow it for every type the diff adds or reshapes. It's required, not optional depth: it holds the evidence to gather, the bar for each role and the report format. Use the diff the user names, or else the branch against its base plus uncommitted changes.

Then check the code around those types:

1. An inner file importing an outer one: SQL, HTTP, ORM, framework or cloud SDK packages in the core. Check with a search of the imports, not by eye.
2. Business decisions in controllers, SQL, repositories or UI code.
3. The same rule written in more than one place.
4. Hidden dependencies: globals, service locators, `time.Now()` or random values inside rules.
5. Layers that add nothing.

"The book says so" is never a reason. Each finding needs the file and line, what goes wrong, and the smallest fix. Suggest moving one use case at a time, never a rewrite.

For component boundaries, SOLID in the book's own terms, partial boundaries, transactions, or splitting into services, read [references/deeper.md](references/deeper.md).
