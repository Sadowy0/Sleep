# Sleep repository

- Keep the product as a single native AppKit menu-bar target plus `SleepTests`.
- The persistent policy has exactly two values: `/usr/bin/pmset -a disablesleep 0` and `1`.
- Only `Sleep/Platform/SystemSleep/PMSetCommandExecutor.swift` may start the read command.
- Only `Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c` may run the fixed privileged `pmset` command or use Authorization Services.
- Tests and builds must never change the host sleep policy.
- After completing user-requested changes, always build and install the app to `/Applications` using `scripts/install_local.sh` and launch it.

<!-- hive-task-storage:start -->
## Hive: zadania i prompty

Kanoniczny katalog tego projektu to `/Users/Mike/Documents/Projects/Menu Bar/Sleep/hive/tasks`. Wszystkie zadania, gotowe do wysłania prompty, zestawy promptów i raporty zapisuj właśnie tam. Każde zadanie ma katalog `T-###-nazwa/` z `TASK.md`, `prompts/` i `runs/`.

Zadanie Hive zakładaj tylko wtedy, gdy użytkownik wyraźnie prosi o zadanie albo o kolejkę. Gdy prosi o prompt, napisz prompt w czacie, żeby mógł go skopiować innemu agentowi. Polecenie „przygotuj N promptów” bez słów zadanie albo kolejka zostaje w czacie. Nie zakładaj wtedy zadań Hive. Kolejka oznacza zadania Hive podzielone do wysłania agentom. Jeśli projekt jest niejednoznaczny, najpierw dopytaj. Hive nie wysyła promptów do Dopplera automatycznie; wysyłka wymaga osobnego działania użytkownika.

Nie zapisuj ich w README, dokumentacji ani poza tym katalogiem. Nie wykrywaj zadań z luźnych plików ani dokumentacji poza `hive/tasks/`. Notatki projektu zapisuj w `/Users/Mike/Documents/Projects/Menu Bar/Sleep/hive/notes`, a błędy w `/Users/Mike/Documents/Projects/Menu Bar/Sleep/hive/errors`; te listy nie są zadaniami i nie trafiają do `hive/tasks/`.
<!-- hive-task-storage:end -->

<!-- BEGIN DOPPLER SHARED PROJECT COORDINATION -->
## Shared agent rules

- Finish the request. Reuse existing code and verify changed areas. Preserve user and peer changes. Never git reset or stash; do not push or deploy without authorization.
- Shared work: doppler_collaboration join/preflight/set_state/board. Commit only your verified changes. Ponytail full. Keep replies brief unless asked for detail.
- Read project and directory AGENTS.md. Bound commands. Before builds, installs, cleanup, Hive, host CLI, Computer Use or specialized work, read the matching section via /Users/Mike/Documents/Projects/0. Personal/0.Doppler/agent-kit/rules/INDEX.md. Ask before global Mac changes.
- Never permanently delete user files. Use agent-trash for removals and the project’s scoped helpers for recognized disposable artifacts.
- For nontrivial work use AI Knowledge once. Reuse supplied <kb> hints, verify against live sources and capture only durable, non-private findings.
<!-- END DOPPLER SHARED PROJECT COORDINATION -->

## GitHub — wszystkie projekty

- Nigdy nie uruchamiaj ani nie steruj GitHub Desktop, również przy błędach logowania.
- Do GitHuba (`git` / `gh`) i Vercela (`vercel`) używaj CLI hosta macOS (M5 Pro, 48 GB RAM) zgodnie z regułami w bloku koordynacji powyżej (z instancji Dopplera wyłącznie przez `/bin/launchctl bootstrap gui/$(id -u) <plist>` z `KeepAlive=false`, `export HOME=/Users/Mike` i czystym `PATH`, nigdy `launchctl submit`, bez kopiowania tokenów i bez otwierania Terminala).
