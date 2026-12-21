# Plan ZST – aplikacja na iPhone’a i iPada

Wersja iOS aplikacji z planem lekcji ZST w Turku (SwiftUI, iOS 17+). Działa tak samo jak wersja na Androida.

## Co potrafi
- **Plan pobierany ze strony szkoły** ze stałego adresu aktualnego planu:
  https://www.zst.net.pl/pliki/plany/!_aktualny_plan/index.html (VULCAN Optivum). Gdy szkoła opublikuje nowy plan,
  aplikacja pobierze go przy następnym otwarciu. Adres można też wpisać ręcznie w Ustawieniach.
- **Wybór klasy i grupy.** Lekcje dzielone (np. `j.angielski-1/2`) widzi tylko wybrana grupa.
- **Podgląd planu innej klasy** (lupa na górze ekranu). Twoja klasa i przypomnienia się nie zmieniają.
- **Motyw jasny, ciemny lub systemowy.**
- **Kolory jak w projekcie „Plan lekcji ZST Turek”**: stały odcień dla każdego przedmiotu, kolorowy pasek,
  granatowy nagłówek, bieżąca lekcja w ramce.
- **Przypomnienie przed lekcją** (domyślnie 9 minut, czas od 1 do 30 minut do ustawienia) z przedmiotem i salą. To cotygodniowe powiadomienia lokalne,
  więc przychodzą też przy zamkniętej aplikacji. Po zmianie planu wystarczy otworzyć aplikację.
- **Dźwięk powiadomienia do wyboru**: dzwonek szkolny, delikatny gong, krótki sygnał (wbudowane), domyślny dźwięk iPhone’a albo cisza. iOS nie pozwala używać dzwonków z telefonu.
- **Kontrola przypomnień w Ustawieniach**: najbliższe przypomnienie, liczba zaplanowanych, ostrzeżenie o wyłączonych powiadomieniach i testowe powiadomienie (za 5 s).
- Kopia planu w telefonie, działa offline.

## Uruchomienie
1. Otwórz `PlanZST.xcodeproj` w Xcode 15 lub nowszym (macOS).
2. W zakładce *Signing & Capabilities* wybierz swój zespół (wystarczy darmowe konto Apple ID).
   Jeśli identyfikator `pl.zst.plan` jest zajęty, zmień go na np. `pl.zst.plan.twojeimie`.
3. Wybierz iPhone’a lub symulator i naciśnij Run.

Dystrybucja do uczniów: TestFlight lub App Store (wymaga konta Apple Developer, 99 USD rocznie).

## Struktura
- `OptivumParser.swift` – parsowanie `lista.html` i `plany/oN.html`, wybór aktualnego planu.
- `Models.swift` – model planu, filtr grup, lista przypomnień tygodniowych.
- `PlanStore.swift` – ustawienia, pobieranie, kopia offline.
- `Reminders.swift` – powiadomienia lokalne.
- `TimetableView.swift`, `SettingsView.swift`, `Theme.swift` – interfejs i kolory.
