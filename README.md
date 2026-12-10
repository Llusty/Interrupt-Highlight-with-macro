# Interrupt Highlight 1.1.0

## Polski

Interrupt Highlight podświetla zdolności i rozpoznawane makra, gdy przeciwnik rzuca zaklęcie. Jedno archiwum obsługuje WoW Retail i Forever. Addon działa samodzielnie.

### Instalacja

1. Zamknij klienta gry i wypakuj katalog `InterruptHighlight` do `Interface/AddOns` wybranego klienta, czyli pod `_retail_` lub `_forever_`. Przy aktualizacji zachowaj kopię poprzedniego katalogu addonu.
2. Uruchom grę i otwórz ustawienia przez `/ih` lub ikonę minimapy. Dotychczasowe ustawienia każdego klienta zostaną wczytane automatycznie.

### Korzystanie

- Wybierz wykrywanie aktualnego celu lub wszystkich widocznych przeciwników. Włącz „Tylko w zasięgu”, jeśli podświetlenie ma uwzględniać zasięg zdolności.
- Dostosuj styl, kolor i rozmiar podświetlenia. Przerwania (True Interrupt) i ogłuszenia zatrzymujące rzucanie (Cast Stop) są podświetlane niezależnie na paskach akcji i w Blizzard Cooldown Managerze. Opcja potencjalnych Cast Stop pozwala podświetlać ogłuszenie przy nieznanej podatności celu.
- Otwórz generator makr focus w ustawieniach. Poza walką możesz utworzyć makro dla obsługiwanej zdolności, przeciągnąć jego ikonę na pasek i wrócić do ustawień. Na Forever generator uwzględnia rangi zaklęć.
- Wybierz polski lub angielski oraz motyw Standard, Forever lub Automatyczny. Motyw Automatyczny wybiera Standard w Retail i motyw Forever w kliencie Forever. Użyj `/ih scan`, aby ponownie przeskanować paski akcji, lub `/ih test`, aby uruchomić podgląd podświetlenia.

**Zgodność.** Retail 12.1.0, 12.1.5 i 12.1.7 oraz Forever 1.60.1.

**Ograniczenie wydania.** Cast Stop na Forever pozostaje nieprzetestowany w rzeczywistej rozgrywce z powodu braku wyuczonego ogłuszenia na testowanej postaci.

## English

Interrupt Highlight highlights abilities and recognized macros when an enemy is casting. One archive supports WoW Retail and Forever. The addon is standalone.

### Installation

1. Close the game client and extract the `InterruptHighlight` folder into `Interface/AddOns` under `_retail_` or `_forever_`. When upgrading, keep a copy of the previous addon folder.
2. Start the game and open settings with `/ih` or the minimap icon. Your existing settings for each client load automatically.

### Usage

- Choose current-target or all-visible-enemy detection. Enable Only in range to check ability range before highlighting.
- Customize glow style, color, and size. True Interrupt and Cast Stop highlight independently on action bars and in Blizzard’s Cooldown Manager. Potential Cast Stops can highlight a stun when the target’s susceptibility is unknown.
- Open the focus macro generator from settings. Outside combat, create a macro for a supported ability, drag its icon to an action bar, and return to settings. The generator supports spell ranks on Forever.
- Choose Polish or English and the Standard, Forever, or Automatic theme. Automatic selects Standard on Retail and the Forever theme on Forever. Use `/ih scan` to rescan action bars or `/ih test` to preview highlighting.

**Compatibility.** Retail 12.1.0, 12.1.5, and 12.1.7, plus Forever 1.60.1.

**Release limitation.** Cast Stop on Forever remains untested in actual gameplay because the test character had no learned stun.

## Licencja / License

Kod addonu / Addon code — [MIT](LICENSE). Source Sans Pro — [SIL Open Font License 1.1](Media/SourceSansPro-OFL.txt).
