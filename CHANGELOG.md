2026-12-28 sikvall
  - Lade till "make install" för snabb och snygg installation
  - Skapade denna CHANGELOG, använder datum och githubnamn i stället
    för versionsnummer.
  - Fixade ett litet fel där spotprisfilernas namn skrevs ut mitt i
    rutan när man körde make.
  - Optimerade utskrift och filsparning i bash/elpris.sh genom att
    ersätta per-rad-anrop av awk/date/bc/seq med ett enda awk-pass per
    tabell, vilket gör körningen betydligt snabbare.
  - Fixade formatteringen så decimalpunkten står på samma kolumn i
    Öre/kWh (p±Δp)-kolumnen.
    

