# Projekt – baza NoSQL Disney w DynamoDB

Projekt na zajęcia z nierelacyjnych baz danych. Zrobiłem bazę danych użytkowników serwisu
typu Disney+ w AWS DynamoDB, dodałem dane, indeksy, zrobiłem backupy, przeniosłem dane na S3
i odpytałem je w Athenie.

Wszystko robiłem w regionie **eu-north-1 (Sztokholm)**.

Ogólnie przepływ wygląda tak:

```
DynamoDB  ->  eksport  ->  S3  ->  Athena (SQL)
```

## Co jest w repo

- `generuj_dane.py` – skrypt w Pythonie, który wygenerował dane i wrzucił je do tabel
- `backup.sh` – komenda, którą zrobiłem pełne backupy
- `athena.sql` – zapytania SQL, które robiłem w Athenie

---

## 1. Tabele

Zrobiłem 5 tabel według modelu z zadania:

- **Accounts** – konta użytkowników, klucz: `AccountID`
- **Profiles** – profile na koncie (np. Mama, Dzieci), klucz: `ProfileID`
- **Sessions** – zalogowane urządzenia, klucz: `SessionID`
- **PlaybackEvents** – historia oglądania, klucz: `ProfileID` + sort key `WatchedAt`
- **MyList** – lista ulubionych, klucz: `ProfileID` + sort key `ContentID`

Wszystkie tabele mają ustawione On-demand, żeby nie trzeba było ustawiać wydajności ręcznie.

W dwóch ostatnich tabelach jest sort key, bo jeden profil ma tam dużo rekordów (dużo obejrzanych filmów,
dużo pozycji na liście). Gdyby kluczem było samo `ProfileID`, każdy nowy rekord nadpisywałby poprzedni,
bo klucz w DynamoDB musi być unikalny. Dopiero para profil + data obejrzenia (albo profil + film)
jest unikalna. Do tego dane są wtedy posortowane, więc łatwo wyciągnąć np. ostatnio oglądane.

Ciekawa rzecz: w DynamoDB nie ma czegoś takiego jak „baza danych” z tabelami w środku jak w SQL.
Każda tabela jest osobna, dlatego np. backup robi się dla każdej tabeli oddzielnie.

## 2. Dane

Dane wygenerowałem skryptem `generuj_dane.py` (Python + boto3), który uruchomiłem w AWS CloudShell.
Wrzucił po **1000 rekordów do każdej tabeli**, czyli razem 5000.

Starałem się, żeby dane miały sens – każdy profil należy do jakiegoś konta, a sesje, historia
i lista ulubionych należą do istniejących profili. DynamoDB nie ma kluczy obcych jak SQL, więc
o to musiał zadbać sam skrypt.

ID mają przedrostki tak jak w przykładach z zadania, np. `ACC#` to konto, `PROF#` profil,
`MOV#` film, `EP#` odcinek, `SER#` serial.

## 3. Indeksy

Zrobiłem indeksy GSI (Global Secondary Index). Bez indeksu tabelę da się szybko przeszukiwać tylko
po jej kluczu. Indeks to jakby druga wersja tabeli ułożona po innym polu, np. po e-mailu.
Robi się je tylko dla pól, po których naprawdę się szuka, bo każdy indeks zajmuje miejsce.

- Accounts → `GSI_Email` (szukanie konta po e-mailu)
- Profiles → `GSI_AccountProfiles` (wszystkie profile danego konta)
- Sessions → `GSI_ByAccount` i `GSI_ByProfile` (sesje konta / profilu)
- PlaybackEvents → `GSI_ByContent` (kto oglądał dany film) i `GSI_ByAccountDate` (historia całej rodziny)
- MyList → `GSI_LastUpdated` (lista ulubionych od ostatnio zmienionych)

## 4. Wybieranie danych

Robiłem zapytania typu **Query** w konsoli (Explore items). Query szuka po kluczu i czyta tylko to,
co trzeba, a Scan czyta całą tabelę.

- Po kluczu tabeli: historia oglądania profilu `PROF#p419` w PlaybackEvents, od najnowszych.
- Po indeksie: kto obejrzał `MOV#frozen2` (indeks `GSI_ByContent`) – wyszło 7 seansów.

W obu przypadkach efektywność była 100%, czyli baza przeczytała tylko te rekordy, które zwróciła.

## 5. Backup pełny

Zrobiłem pełny backup każdej tabeli (nazwy typu `Accounts-full-backup`). To kopia całej tabeli
z danego momentu.

Najpierw próbowałem z konsoli, ale wyskoczył błąd z uprawnieniami roli IAM
(`AWSBackupDefaultServiceRole`). Okazało się, że konsola utworzyła tę rolę dopiero w momencie
kliknięcia i uprawnienia nie zdążyły zadziałać. Dlatego backup zrobiłem komendą w CloudShell
(jest w `backup.sh`), która robi backup bezpośrednio w DynamoDB.

## 6. Backup przyrostowy

Jako backup przyrostowy włączyłem **Point-in-Time Recovery (PITR)** we wszystkich tabelach,
na 35 dni. Różnica jest taka, że pełny backup kopiuje całą tabelę, a PITR zapisuje tylko zmiany
i pozwala cofnąć tabelę do dowolnej sekundy z ostatnich 35 dni (ale nie sprzed włączenia PITR).

## 7. Przeniesienie danych na S3

Utworzyłem kubełek S3 `disney-nosql-dawid-2026` i wyeksportowałem do niego wszystkie tabele
(Exports to S3, Full export, format DynamoDB JSON). Każda tabela trafiła do swojego folderu.

Żeby eksport działał, trzeba mieć włączone PITR. W folderze eksportu są pliki `manifest`
(opis eksportu) i folder `data/`, w którym są właściwe dane spakowane jako `.json.gz`.

## 8. Athena

Athena pozwala pisać SQL na plikach w S3. Najpierw ustawiłem folder na wyniki zapytań
(`athena-results/` w moim kubełku), potem:

1. utworzyłem bazę `disney`,
2. utworzyłem tabelę `playback_events`, która wskazuje na folder `data/` z eksportu PlaybackEvents,
3. zrobiłem `SELECT` żeby zobaczyć dane,
4. zrobiłem zapytanie z `GROUP BY` – 10 najczęściej oglądanych tytułów i ile razy obejrzano je do końca.

Trochę kłopotu było z formatem, bo DynamoDB zapisuje każdą wartość z typem, np.
`"ProfileID": {"S": "PROF#p1"}`, więc w zapytaniach trzeba pisać `Item.ProfileID.S`.

Dlaczego Athena, a nie po prostu DynamoDB? DynamoDB nie ma `GROUP BY` ani `JOIN` i nadaje się
do szybkich zapytań w aplikacji. Do analiz na wszystkich danych lepiej mieć kopię w S3
i liczyć w Athenie, żeby nie obciążać bazy.
