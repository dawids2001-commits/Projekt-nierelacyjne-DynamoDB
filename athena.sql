-- Zapytania w Athenie (region eu-north-1)
-- Kazde uruchamialem osobno, bo Athena przyjmuje tylko jedno polecenie naraz.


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
