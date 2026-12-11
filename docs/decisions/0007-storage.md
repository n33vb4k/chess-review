# 0007: Store each review as one JSON blob in SwiftData

**Context.** Reviews need to survive app restarts so they don't have to be re-analysed.

**Decision.** A SwiftData `SavedReview` model holds the whole `GameReview` as encoded
JSON (`@Attribute(.externalStorage)`), plus a few columns (names, result, accuracies)
for the list screen.

**Why not model moves as related rows?** A review is written once and always read
whole: there are no queries like "all my blunders on move 12". Relational modelling
would add schema and migration work for no benefit. If cross-game statistics ("my most
common mistakes") are added later, that's the time to extract columns or tables.
