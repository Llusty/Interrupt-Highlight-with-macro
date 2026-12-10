local _, IH = ...
if not IH.client then return end

local pl = {
    ["Automatic"] = "Automatyczny",
    ["Standard"] = "Standard",
    ["Forever"] = "Forever",
    ["Automatic uses Standard on Retail and the Forever theme on Forever."] = "Tryb automatyczny używa motywu Standard w Retail i motywu Forever w Forever.",
    ["ON"] = "WŁ.",
    ["OFF"] = "WYŁ.",
    ["Left-click: Open settings"] = "Lewy przycisk: ustawienia",
    ["Right-click: Print status"] = "Prawy przycisk: status",
    ["Right-click: Toggle highlighting"] = "Prawy przycisk: przełącz podświetlanie",
    ["Open Interrupt Highlight"] = "Otwórz Interrupt Highlight",
    ["Detection"] = "Wykrywanie",
    ["Enable highlighting"] = "Włącz podświetlanie",
    ["Only in range"] = "Tylko w zasięgu",
    ["Highlight Cooldown Manager"] = "Podświetlaj Cooldown Manager",
    ["Target only"] = "Tylko aktualny cel",
    ["All visible enemies"] = "Wszyscy widoczni wrogowie",
    ["Glow style"] = "Styl podświetlenia",
    ["Glow appearance"] = "Wygląd podświetlenia",
    ["Classic"] = "Klasyczny",
    ["Modern"] = "Nowoczesny",
    ["Assisted"] = "Wspomagany",
    ["Size"] = "Rozmiar",
    ["Thickness"] = "Grubość",
    ["Choose color"] = "Wybierz kolor",
    ["Preview"] = "Podgląd",
    ["Preview glow"] = "Podgląd podświetlenia",
    ["Cast Stop color"] = "Kolor Cast Stop",
    ["Enable Cast Stop"] = "Włącz Cast Stop",
    ["Potential Cast Stops"] = "Potencjalne Cast Stop",
    ["Highlight casts when stun susceptibility is unknown."] = "Podświetlaj, gdy podatność celu na ogłuszenie jest nieznana.",
    ["Cast Stop in CDM"] = "Cast Stop w CDM",
    ["Requires Highlight Cooldown Manager."] = "Wymaga włączonego podświetlania Cooldown Managera.",
    ["Cast Stop (stuns)"] = "Cast Stop (ogłuszenia)",
    ["Focus macros"] = "Makra focus",
    ["Open generator"] = "Otwórz generator",
    ["Scan action bars"] = "Skanuj paski akcji",
    ["Reset preferences"] = "Resetuj ustawienia",
    ["Reset all preferences?"] = "Zresetować wszystkie ustawienia?",
    ["Your macros are kept."] = "Twoje makra zostaną zachowane.",
    ["Cancel"] = "Anuluj",
    ["Confirm reset"] = "Potwierdź reset",
    ["Fixed texture thickness; adjustable only for border fallback."] = "Stała grubość tekstury. Regulacja dotyczy zastępczego obrysu.",
    ["Create focus-first macros and drag them to your action bar."] = "Utwórz makra z priorytetem dla focusa i przeciągnij je na pasek.",
    ["Focus macro generator"] = "Generator makr focus",
    ["True Interrupt"] = "True Interrupt (przerwanie)",
    ["Cast Stop"] = "Cast Stop",
    ["macro-only CC"] = "CC tylko w makrze",
    ["Unavailable"] = "Niedostępne",
    ["Refresh list"] = "Odśwież listę",
    ["Back to settings"] = "Wróć do ustawień",
    ["Close"] = "Zamknij",
    ["Create"] = "Utwórz",
    ["Ready"] = "Gotowe",
    ["Refresh"] = "Odśwież",
    ["No macro yet"] = "Brak makra",
    ["Drag a READY generated character macro onto an action bar. Creation does not pick up the icon."] = "Przeciągnij ikonę gotowego makra postaci na pasek akcji.",
    ["COMBAT: macro actions unavailable. Refresh outside combat."] = "Operacje na makrach są dostępne po walce.",
    ["No supported abilities found."] = "Brak wykrytych obsługiwanych zdolności.",
    ["Abilities: %d. Hover a row to preview its macro."] = "Zdolności: %d. Najedź na wiersz, aby zobaczyć treść makra.",
    ["%s is unavailable."] = "%s jest niedostępne.",
    ["focus slash commands unavailable"] = "Polecenia focus są niedostępne.",
    ["localized rank unavailable"] = "Brak lokalnej nazwy rangi.",
    ["Localized name and rank do not resolve to spell %s."] = "Lokalna nazwa i ranga nie odpowiadają zaklęciu %s.",
    ["unsafe spell token"] = "Nazwa zaklęcia nie nadaje się do użycia w makrze.",
    ["macro exceeds client byte limit"] = "Treść makra przekracza limit klienta.",
    ["FocusHelp"] = "Żywy wrogi focus ma pierwszeństwo. W innym przypadku makro zapamiętuje cel jako focus, wybiera wroga, próbuje rzucić zaklęcie, przywraca cel, czyści focus i włącza atak. Przyjazny lub martwy focus zostanie zastąpiony. Nieudany cast także może zmienić cel i atak.",
    ["Color picker unavailable"] = "Natywny wybór koloru jest niedostępny.",
    ["Changes unavailable in combat"] = "Zmiany niedostępne podczas walki.",
}
local en = {
    FocusHelp = "A living hostile focus takes priority. Otherwise the macro remembers your target as focus, selects an enemy, tries to cast, restores the target, clears focus and starts attack. Friendly or dead focus is replaced. A failed cast can still change target and attack.",
}

function IH.L(key)
    local language = IH.db and IH.db.language
    return language == "plPL" and (pl[key] or en[key] or key) or en[key] or key
end

function IH.SetLanguage(language)
    if language ~= "enUS" and language ~= "plPL" then return end
    IH.db.language = language
    IH.UITheme.RefreshFonts()
    IH.RefreshPanel()
    IH.RefreshMacroRows()
end
