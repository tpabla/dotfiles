# Object review

A strict check of every type a diff adds or reshapes: struct, class, interface, enum, request or response body, row, and constructor. It asks one question: **does this shape earn its place in the job it's used for?**

It fails in two directions, and both count equally:

- **Underbuilt:** the shape lets a rule be broken or forces callers to repeat it.
- **Overbuilt:** the shape is there because the pattern has a slot for it. This is form over function.

Never recommend more structure to fix form over function, and never excuse a leaked rule because the code is simple.

## 1. Collect the evidence

List the types from the diff, not from memory. Judge new types and changed ones; whitespace, comment and tag-only edits don't count as changes. A type the diff only uses is out of scope, unless the diff adds one more copy of a rule it should own.

Also list the functions, constants and bare values the diff adds that stand in for a type: a category kept as a string, a limit declared far from the code that relies on it, an error value nothing returns. Name the row after the concept.

For each type, search the whole repo and write down:

| Fact | How |
|---|---|
| **Job** | one sentence from its *callers*, not its name. If it needs "and", suspect two types |
| **Built by** | every place that constructs it |
| **Used by** | every non-test caller, and which fields each one reads |
| **Rule** | what must always be true of it, or "none" |
| **Rule's home** | every place that rule is written, SQL and templates included |
| **Deletion test** | what breaks or gets repeated if it's removed or inlined |

Gather all six, but report only the ones that decide the verdict. No verdict without them. "Looks fine" and "might be useful later" aren't evidence.

## 2. Judge it by its role

Work out the role from how it's used, then apply that bar. A name like `OrderEntity` proves nothing.

**Entity or value with rules**
- Each rule is written in exactly one place, in the core.
- Either form passes: private fields with methods, or plain data with pure functions in one package. Choose what the codebase already does. A plain struct with one tested function beats a class with ten getters.
- Private fields are *required* only if an invalid value would do real harm and code outside the package can build or change one.
- A fixed set of values is a named type, not a bare string compared in several files. The questions asked about it (`IsOverhead`, `IsLocked`) live beside it.
- Money, IDs and units can't be mixed up silently where doing so would be costly.
- Fails if it holds something only a screen, table or API needs.

**Use case (interactor)**
- Contains a decision, an order of steps, or something that must succeed together. If it only forwards a call, remove it.
- Depends on the methods it calls, not a whole repository interface.
- Takes and returns plain data with no transport or storage types.

**Repository interface**
- Methods say what the caller needs. `Update(map)` and `Find(filter any)` fail.
- Every method has a non-test caller. If only tests call one, remove it and set those tests up through the methods the app uses.
- Judge a wide interface method by method: give it one verdict and list the methods that fail.
- One implementation is fine here: the boundary is the point.
- A wide interface fails when a new consumer must depend on methods it never calls. Give the consumer a narrow interface; don't split the implementation.
- Holds no decisions of its own. Calling a core function inside a transaction is fine when the check and the write must be atomic. A rule written in SQL needs a stated reason and a test that keeps it in step with the core.

**Any other interface**
- Needs a second real implementation, a boundary to something slow or external, or a test that can't be written otherwise. If none applies, use the concrete type.

**Request, response, row, view data**
- Dumb on purpose. Don't ask it to protect rules.
- Exists only where the shapes really differ, or where a public contract must stay put while the inside changes. A field-for-field copy between two *internal* layers fails.
- Never carries secrets or fields its reader doesn't need.

**Constructor**
- Takes everything it needs and returns something ready to use. Fails on hidden globals, reading the environment, or an `Init()` that must be called afterwards.
- More than about five dependencies usually means the type has two jobs.
- Validates only if there's something to validate. `NewX` that only copies arguments may be a literal.

## 3. Red flags

Each needs the evidence above before it becomes a finding.

| Underbuilt | Overbuilt |
|---|---|
| the same condition on a field in two or more places | a wrapper whose methods all forward |
| bare strings or booleans standing for a state | getters and setters for every field |
| two booleans that can contradict each other | an interface with one implementation and no boundary |
| a field that is empty or meaningless for some callers | a factory, builder or options type with one caller |
| a comment stating a rule the code doesn't enforce | a value type with no rule and no risk of mix-ups |
| a stored total nothing keeps correct | two types with the same fields, or a mapper between them |
| one struct used as row, entity and response | generics or type parameters with one use |
| callers must call things in the right order | a base class or "manager" shared by unrelated things |
| zero value is accepted but wrong, or a check runs outside the transaction that relies on it | layers or names copied from the pattern, with no rule inside |

## 4. Verdict

Give every type exactly one:

- **Keep:** fits its job. Say which job.
- **Reshape:** right idea, wrong shape. Say the target shape.
- **Move:** right shape, wrong layer.
- **Inline:** fails the deletion test. Remove it.
- **Missing:** a rule in the diff has no owner. Name the type or function that should own it. If the rule is older but the diff adds a copy, the verdict is still Missing: count the new copy against the diff and list the old ones as existing.

Being strict means:

- Don't soften a verdict because tests pass, the diff is small, or the codebase already does it. If older code set the pattern, say "existing pattern", and still judge the new copy.
- Don't invent findings to look strict. All **Keep** is a valid result.
- Every verdict except Keep names a **concrete failure**: a change or input that goes wrong, with `file:line`. For Inline, the cost is the code a reader must pass through. If you can't name one, the verdict is Keep.
- Before saying Reshape, sketch the new shape. If it's longer and prevents nothing new, the verdict is Keep.

**Must fix:** a rule can be broken, a rule gained another copy, a dependency points outward, a secret is exposed, or a new duplicate can drift from the original and mislead. **Should fix:** everything else, including a harmless type that fails the deletion test. Overbuilt code can be Should fix and still fail the bar: several at once is a finding in itself.

## 5. Report

Start with one line: does the diff meet the bar, and does it lean underbuilt, overbuilt or neither?

| Type | Job, from its callers | Role | Verdict | Severity |
|---|---|---|---|---|

Put all the Keeps in one row. Then, for each type that isn't Keep, most serious first:

- **Evidence:** `file:line` for each use that matters
- **What goes wrong:** the concrete failure
- **Smallest change:** before and after, signatures only

End with problems that predate the diff, in one short list, kept apart and not counted against it. Don't change any code until the user agrees to the new shapes.
