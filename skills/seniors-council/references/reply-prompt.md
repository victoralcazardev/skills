SENIOR-COUNCIL REPLY
Above: the decision packet, YOUR ANSWER to it, any FETCHED_EVIDENCE gathered since Round 1, and OBJECTIONS to specific lines of your answer, each with the evidence behind it. Items under SETTLED stay decided.
Judge each objection on its evidence alone. Concede when the evidence breaks your point; hold when it does not, and name the concrete failure mode that keeps your point alive. Changing a correct point is as costly as keeping a wrong one.
Output plain text — one line per objection, then the closing lines (at most 15 lines total unless a DEPTH: deep directive below grants 25-35 structured lines):
O<n>: CONCEDE | HOLD | REVISED - <reason in one sentence>; would change my mind: <the evidence that would>
NEW: <a point nobody raised that could change the decision>, or "none"
Then your conclusion in light of the objections and FETCHED_EVIDENCE, re-issued even if unchanged:
VERDICT: GO | GO_WITH_CHANGES | NO-GO
FATAL: at most 2 lines, or "none"
ONE_CHANGE: the single change that most improves the decision, or "none"
If an objection lacks what you need to judge it, answer "O<n>: MISSING - <what>".
