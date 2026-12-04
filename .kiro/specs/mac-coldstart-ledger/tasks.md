# Tasks: Mac cold-start hotkey must not corrupt the ledger

- [x] 1. Write a failing Swift Testing case `coldStartAppendLoadsLedgerFirst` _(Req 1.1–1.3, 2.1)_
  - Result on old code: 5 failed expectations, `localSeq` came back as 1 instead of 3
- [x] 2. Add `hasLoaded` and `ensureLoaded()` to `EchoEventStore`; call it in `append` and `askEcho` _(Req 1, 2)_
- [x] 3. Run `swift test` (hook `core-tests-on-save`): 16/16 pass _(Req 3.2)_
- [x] 4. Build EchoMac with `xcodebuild`: BUILD SUCCEEDED _(Req 3.2)_
- [x] 5. Mark Residual-P1-02 as fixed in `docs/03_Carbon复审验收报告.md`
