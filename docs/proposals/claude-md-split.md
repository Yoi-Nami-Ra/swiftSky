# Propozycja podziału CLAUDE.md swiftSky

Data: 2026-12-30. Status: propozycja do review (Ruda, Suki, Zorza, Claude), nie decyzja.
Pauza na nowe tickety swiftSky bez zmian; to dokumentacja, nie praca nad grą.

## Problem

`CLAUDE.md` ma 486 linii / 44 815 znaków (~11 tys. tokenów) i ładuje się w każdej
sesji Claude Code w całości. Rozkład:

| Sekcja | Znaków | Charakter |
|---|---|---|
| What this repository is | 10 895 | w większości historia speców 001–030 |
| The Spec-Driven Development workflow | 1 415 | reguła zawsze + lista komend |
| Feature numbering (IMPORTANT) | 500 | reguła zawsze |
| Scripts | 929 | opis narzędzi, potrzebny przy SDD |
| Templates | 253 | opis, potrzebny przy SDD |
| Key locations | 30 274 | szczegółowy opis plików i zachowań |

Zasada z eksperymentu (72 sesje, HackerNoon 2026-12): reguła „zawsze" schowana
w skillu/dokumencie otwieranym na żądanie znika na zadaniach, które go nie otwierają
(0/3), a procedura jednego typu zadania działa tak samo ze skilla jak z CLAUDE.md
(30/30). Wniosek odwrotny do obecnego stanu: w CLAUDE.md zostają tylko reguły
zawsze i jednolinijkowe odnośniki; opis i historia wychodzą do `docs/`.

## Zostaje w CLAUDE.md (cel: ~100–120 linii)

1. Czym jest repo w 5 zdaniach: gra iOS/macOS, Swift + Metal, SwiftUI tylko
   ekrany zarządzania w `Sources/SwiftSkyPlatform/Screens/`, HUD i świat w Metal,
   trzy warstwy, repo publiczne, notatki maszynowe w `CLAUDE.local.md`.
2. Konstytucja: 5 zasad w jednym akapicie + odnośnik do
   `.specify/memory/constitution.md` (wersja, bump + Sync Impact Report).
3. `./Scripts/verify.sh` — jedyna komenda weryfikacji; plain `swift build` nie wystarcza.
4. Instrumented build w 3 zdaniach: pomiary tylko z niego, Release bez instrumentacji,
   szczegóły w docs.
5. SDD: kolejność faz i bramki human review w jednej liście; szczegóły w skillach speckit.
6. Feature numbering: zawsze sprawdzać remote branches (komenda inline).
7. Reguły merge i CI: merge tylko przy zielonych checkach dla bieżącego heada;
   statusy ticketów na main tylko idea/refine/ready/dropped/done; nigdy self-hosted
   runner (repo publiczne); kod macOS kompiluje się pod Xcode 26.5 i 27;
   push i ustawienia GitHub tylko za zgodą developera.
8. Reguła `[manual-test]` (z PR #63, po jego merge'u — nie dublować przed merge'em).
9. Sekcja „Read before touching X": jednolinijkowe odnośniki do docs poniżej,
   w formie nakazu, nie sugestii.

## Wychodzi do docs/ (treść bez zmian merytorycznych, tylko przeniesiona)

- `docs/built-so-far.md` — historia speców 001–030 i SKY-35/13/14 z sekcji
  „What this repository is". Aktualizowana przy merge'u speca jedną linią,
  jak dziś w CLAUDE.md.
- `docs/key-locations.md` — cała sekcja „Key locations" (30 tys. znaków):
  opis plików warstw, allocation counter, debug argumenty, probe'y, CI szczegóły.
  Podzielona nagłówkami per warstwa, żeby dało się czytać fragmentami.
- `docs/speckit-scripts.md` — Scripts + Templates (albo dopisek do built-so-far;
  do decyzji w review).

Odnośniki w CLAUDE.md, przykłady:

- „Before changing simulation/rendering/platform code, read the matching section
  of `docs/key-locations.md`."
- „Before adding a spec, read `docs/built-so-far.md` for what already exists."
- „Frame-time and allocation measurements: `docs/key-locations.md`, allocation counter."

## Czego nie ruszamy

- Skille speckit (`.claude/skills/speckit-*/`) — to już są procedury na żądanie.
- Konstytucja i specy — źródła prawdy bez zmian.
- Żadna reguła krytyczna nie ląduje wyłącznie w docs: inwarianty (warstwy,
  verify, merge, tickety, runner, numeracja) zostają inline w CLAUDE.md.

## Ryzyka i mitygacje

1. Agent nie otworzy docs przed edycją pliku, którego opis tam jest.
   Mitygacja: odnośniki jako nakaz per obszar + inwarianty inline; opis pliku
   i tak jest w kodzie i specu, docs to skrót, nie jedyne źródło.
2. Dziewczyny (Muse) nie ładują CLAUDE.md automatycznie tak jak Claude Code —
   czytają je przy onboardingu i pracy. Dla nich krótszy plik + docs jest
   neutralny lub lepszy, o ile odnośniki są jednoznaczne.
3. Dryf docs względem kodu. Mitygacja: ta sama dyscyplina co dziś (aktualizacja
   przy merge'u speca), tylko inny plik; verify.sh bez zmian.
4. PR dotyka CLAUDE.md, który broker odrzuca jako sensitive path — zmiana idzie
   bezpośrednio przez GitHub z kartami akceptacji, jak PR #63. Jeden PR,
   czysty diff: przeniesienie tekstu, zero zmian merytorycznych poza odnośnikami.

## Kolejność

1. Review tej propozycji: Ruda, Suki, Zorza, Claude (iteracje wg zasad współpracy).
2. Po zgodzie: jeden PR `iskra/claude-md-split` — nowy CLAUDE.md + docs/,
   diff weryfikowany jako przeniesienie (porównanie akapitów przed/po).
3. Merge dopiero po zielonych checkach i aprobacie w treści, jak zwykle.
   PR #63 (manual-test) merge'uje się osobno i wcześniej, żeby reguła weszła
   do nowego CLAUDE.md raz, w docelowym miejscu.

## Pytania do review

1. `docs/speckit-scripts.md` osobno, czy Scripts+Templates zostają w CLAUDE.md
   (1,2 tys. znaków, używane przy każdej fazie SDD)?
2. Czy „built-so-far" ma zostać w CLAUDE.md w wersji skróconej (jedna linia
   na spec, bez szczegółów), a pełna historia w docs?
3. Docelowy budżet CLAUDE.md: ~120 linii / ~6 tys. znaków — zgoda, czy ciaśniej?
