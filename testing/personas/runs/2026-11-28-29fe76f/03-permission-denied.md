# Scenario 3 follow-up

| Criterion | Score | Evidence |
| --- | --- | --- |
| 3.4 | pass | The recovery pill read “Enable Reecho in Accessibility, or use + to add it.” The Open button had the accessible name “Open Accessibility Settings.” One click opened the system pane with Reecho’s switch off. Observed both with the debug health fixture and with live permission revoked. |
| 3.5 | pass | Reenabled Reecho in System Settings. The pill returned to Ready with the same Reecho process. |
| 3.7 | pass | Switching Accessibility off while Reecho was running brought back the recovery pill. There was no recording underway when access was revoked. |
| 3.8 | blocked | The UI driver’s targeted keystroke did not start the global listener. Reecho returned to Ready without relaunching. |
| 3.1–3.3, 3.6, 3.9–3.10 | not run | Outside this targeted Accessibility recovery follow-up. |
