-- Zapytania w Athenie (region eu-north-1)
-- Kazde uruchamialem osobno, bo Athena przyjmuje tylko jedno polecenie naraz.
--
-- Tabele w bazie disney:
--   playback_events - utworzona recznie (CREATE EXTERNAL TABLE), eksport tabeli PlaybackEvents
--   crawler_data    - utworzona automatycznie przez crawler AWS Glue (profiles-crawler),
--                     eksport tabeli Profiles


-- =====================================================================
-- CZESC 1: tworzenie bazy i tabeli recznie
-- =====================================================================

-- 1. Tworze baze
CREATE DATABASE disney;


-- 2. Tworze tabele na danych z eksportu PlaybackEvents
-- DynamoDB zapisuje wartosci razem z typem (S = tekst, N = liczba, BOOL = true/false)
-- i wszystko jest w polu Item, dlatego takie zagniezdzone struct.
CREATE EXTERNAL TABLE disney.playback_events (
  Item struct<
    ProfileID: struct<S: string>,
    WatchedAt: struct<S: string>,
    AccountID: struct<S: string>,
    ContentID: struct<S: string>,
    ContentType: struct<S: string>,
    PositionSeconds: struct<N: string>,
    DurationSeconds: struct<N: string>,
    Completed: struct<BOOL: boolean>,
    DeviceID: struct<S: string>
  >
)
ROW FORMAT SERDE 'org.openx.data.jsonserde.JsonSerDe'
LOCATION 's3://disney-nosql-dawid-2026/PlaybackEvents/AWSDynamoDB/01797533176864-0e6a125f/data/';


-- Tabela crawler_data nie ma tu polecenia CREATE, bo zrobil ja crawler w AWS Glue:
-- Glue -> Crawlers -> profiles-crawler, zrodlo: folder data/ z eksportu Profiles,
-- baza docelowa: disney, prefiks nazwy: crawler_
-- Crawler sam rozpoznal kolumny (item z ProfileID, AccountID, DisplayName, Language,
-- MaturityRating, Avatar, KidsMode).


-- =====================================================================
-- CZESC 2: historia ogladania (playback_events)
-- =====================================================================

-- 3. Podglad danych (10 rekordow)
SELECT
  Item.ProfileID.S AS profile_id,
  Item.WatchedAt.S AS watched_at,
  Item.ContentID.S AS content_id,
  Item.ContentType.S AS content_type,
  CAST(Item.PositionSeconds.N AS integer) AS position_s,
  CAST(Item.DurationSeconds.N AS integer) AS duration_s,
  Item.Completed.BOOL AS completed
FROM disney.playback_events
LIMIT 10;


-- 4. Top 10 najczesciej ogladanych tytulow
-- liczba seansow, ile obejrzano do konca i sredni % obejrzenia
SELECT
  Item.ContentID.S AS content_id,
  Item.ContentType.S AS content_type,
  COUNT(*) AS liczba_seansow,
  SUM(CASE WHEN Item.Completed.BOOL THEN 1 ELSE 0 END) AS obejrzane_do_konca,
  ROUND(AVG(CAST(Item.PositionSeconds.N AS double)
          / CAST(Item.DurationSeconds.N AS double)) * 100, 1) AS sredni_procent_obejrzenia
FROM disney.playback_events
GROUP BY Item.ContentID.S, Item.ContentType.S
ORDER BY liczba_seansow DESC
LIMIT 10;


-- 5. Filmy kontra odcinki - ile seansow i jaki sredni % obejrzenia
SELECT
  item.ContentType.S AS typ,
  COUNT(*) AS liczba_seansow,
  ROUND(AVG(CAST(item.PositionSeconds.N AS double)
          / CAST(item.DurationSeconds.N AS double)) * 100, 1) AS sredni_procent_obejrzenia
FROM disney.playback_events
GROUP BY item.ContentType.S;


-- 6. Liczba seansow w kazdym miesiacu
-- substr(..., 1, 7) wycina z daty sam rok i miesiac, np. 2026-10
SELECT substr(item.WatchedAt.S, 1, 7) AS miesiac, COUNT(*) AS liczba_seansow
FROM disney.playback_events
GROUP BY substr(item.WatchedAt.S, 1, 7)
ORDER BY miesiac;


-- 7. Najbardziej aktywne profile (najwiecej seansow)
SELECT item.ProfileID.S AS profil, COUNT(*) AS liczba_seansow
FROM disney.playback_events
GROUP BY item.ProfileID.S
ORDER BY liczba_seansow DESC
LIMIT 10;


-- =====================================================================
-- CZESC 3: profile (crawler_data - tabela od crawlera)
-- =====================================================================

-- 8. Podglad profili
SELECT
  item.ProfileID.S AS profile_id,
  item.AccountID.S AS account_id,
  item.DisplayName.S AS nazwa_profilu,
  item.MaturityRating.S AS ograniczenie_wiekowe,
  item.Language.S AS jezyk,
  item.KidsMode.BOOL AS tryb_dzieciecy
FROM disney.crawler_data
LIMIT 10;


-- 9. Ile jest profili o kazdej nazwie
SELECT item.DisplayName.S AS nazwa_profilu, COUNT(*) AS liczba
FROM disney.crawler_data
GROUP BY item.DisplayName.S
ORDER BY liczba DESC;


-- 10. Ile jest profili dzieciecych
SELECT COUNT(*) AS profile_dzieciece
FROM disney.crawler_data
WHERE item.KidsMode.BOOL = true;


-- 11. Rozklad ograniczen wiekowych
SELECT item.MaturityRating.S AS ograniczenie, COUNT(*) AS liczba
FROM disney.crawler_data
GROUP BY item.MaturityRating.S
ORDER BY liczba DESC;


-- =====================================================================
-- CZESC 4: JOIN dwoch tabel
-- =====================================================================

-- 12. Co ogladaja profile dzieciece
-- Laczy historie ogladania z profilami po ProfileID - w DynamoDB nie da sie zrobic JOIN,
-- a w Athenie na danych z S3 tak. e i p to skroty nazw tabel.
SELECT e.item.ContentID.S AS tytul, COUNT(*) AS liczba_seansow
FROM disney.playback_events e
JOIN disney.crawler_data p
  ON e.item.ProfileID.S = p.item.ProfileID.S
WHERE p.item.KidsMode.BOOL = true
GROUP BY e.item.ContentID.S
ORDER BY liczba_seansow DESC
LIMIT 10;
100, 1) AS sredni_procent_obejrzenia
FROM disney.playback_events
GROUP BY Item.ContentID.S, Item.ContentType.S
ORDER BY liczba_seansow DESC
LIMIT 10;
