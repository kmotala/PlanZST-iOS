# Plan ZST w AltStore

## Dla uczniów: instalacja
1. Zainstaluj **AltStore Classic** na iPhonie według instrukcji z https://altstore.io (potrzebny komputer z AltServer i Apple ID).
2. W AltStore: zakładka **Sources** → **+** → wklej adres źródła:
   `https://raw.githubusercontent.com/kmotala/PlanZST-iOS/main/altstore/source.json`
3. Otwórz źródło „Plan ZST” i naciśnij **Free / Install**.
4. Przy darmowym Apple ID aplikację trzeba odświeżać co 7 dni (AltStore robi to sam, gdy komputer z AltServer jest w tej samej sieci Wi-Fi).

Nowe wersje pojawiają się w AltStore w zakładce **Updates**.

## Dla autora: wydanie nowej wersji
1. Wpisz opis zmian w `altstore/whatsnew.txt` i wypchnij go na `main`.
2. Na GitHubie: **Actions** → **Wydanie AltStore** → **Run workflow** → wpisz numer wersji (np. `1.1`).
   (Można też wypchnąć tag: `git tag v1.1 && git push origin v1.1`.)
3. Workflow **Wydanie AltStore** zbuduje IPA, utworzy GitHub Release z plikiem `PlanZST.ipa`
   i dopisze wersję (rozmiar, data, link) na początek `altstore/source.json`.

## Wymagania
- Repozytorium musi być **publiczne**: AltStore pobiera `source.json`, ikonę i IPA bez logowania do GitHuba.
- Aplikacja nie używa dodatkowych uprawnień (entitlements) ani danych prywatnych, więc `appPermissions` są puste.
  AltStore sprawdza to z plikiem IPA przy instalacji: jeśli kiedyś dojdą np. widżety lub App Groups, dopisz je tutaj.

## AltStore Classic a AltStore PAL
To źródło jest dla **AltStore Classic** (cały świat, IPA podpisuje Apple ID ucznia).
**AltStore PAL** (alternatywny sklep w UE) wymaga konta Apple Developer (99 USD/rok), notaryzacji aplikacji przez Apple
i pola `marketplaceID`, więc to osobny, dłuższy proces.
