"""
Generator danych testowych dla bazy Disney+ w DynamoDB.

Wstawia po 1000 rekordow do kazdej z 5 tabel:
Accounts, Profiles, Sessions, PlaybackEvents, MyList.

Dane sa spojne: profile naleza do istniejacych kont,
a sesje, historia ogladania i listy ulubionych do istniejacych profili.

Uruchomienie (np. w AWS CloudShell):
    python3 generuj_dane.py
"""

import random
from datetime import datetime, timedelta, timezone

import boto3

REGION = "eu-north-1"   # region, w ktorym sa tabele (Sztokholm)
N = 1000                # liczba rekordow w kazdej tabeli

random.seed(42)         # stale ziarno = przy kazdym uruchomieniu te same dane

dynamodb = boto3.resource("dynamodb", region_name=REGION)

# ---------- slowniki do losowania ----------
IMIONA = ["Anna", "Maria", "Piotr", "Jan", "Kasia", "Tomasz", "Ola", "Marek",
          "Ewa", "Pawel", "Zofia", "Adam", "Julia", "Michal", "Lena", "Dawid",
          "Maria", "Dave", "Sofia", "Lucas", "Emma", "Noah", "Mia", "Leon"]
NAZWISKA = ["Nowak", "Kowalski", "Wisniewski", "Lopez", "Kim", "Smith",
            "Muller", "Rossi", "Garcia", "Dubois", "Novak", "Larsen",
            "Zielinski", "Wojcik", "Kaminski", "Lewandowski"]
KRAJE = ["PL", "US", "DE", "FR", "ES", "IT", "SE", "GB", "NL", "CZ"]
STATUSY = ["ACTIVE"] * 8 + ["PAST_DUE", "CANCELLED"]   # wiekszosc kont aktywna

NAZWY_PROFILI = ["Mom", "Dad", "Kids", "Teen", "Guest", "Grandma",
                 "Me", "Living room", "Partner", "Junior"]
JEZYKI = ["en", "pl", "de", "fr", "es", "it", "sv"]
AVATARY = ["mickey_02", "stitch_01", "elsa_03", "yoda_01", "groot_02",
           "nemo_01", "woody_04", "moana_01", "simba_02", "baymax_01"]

URZADZENIA = ["AppleTV", "iPhone", "iPad", "SamsungTV", "LGTV", "Android",
              "Chromecast", "PS5", "Xbox", "MacBook", "WebBrowser"]
REGIONY_AWS = ["eu-central-1", "eu-north-1", "eu-west-1", "us-east-1", "us-west-2"]

# Katalog tytulow: (ContentID, ContentType, dlugosc w sekundach)
TYTULY = [
    ("MOV#frozen", "MOVIE", 6120), ("MOV#frozen2", "MOVIE", 6180),
    ("MOV#insideout", "MOVIE", 5700), ("MOV#insideout2", "MOVIE", 5760),
    ("MOV#moana", "MOVIE", 6420), ("MOV#encanto", "MOVIE", 6120),
    ("MOV#lionking", "MOVIE", 5280), ("MOV#toystory", "MOVIE", 4860),
    ("MOV#coco", "MOVIE", 6300), ("MOV#zootopia", "MOVIE", 6480),
    ("MOV#avengers_endgame", "MOVIE", 10860), ("MOV#ironman", "MOVIE", 7560),
    ("MOV#starwars_iv", "MOVIE", 7260), ("MOV#up", "MOVIE", 5760),
    ("SER#bluey", "SERIES", 0), ("SER#mandalorian", "SERIES", 0),
    ("SER#loki", "SERIES", 0), ("SER#ahsoka", "SERIES", 0),
    ("SER#simpsons", "SERIES", 0), ("SER#andor", "SERIES", 0),
]
for s in range(1, 3):
    for e in range(1, 9):
        TYTULY.append((f"EP#mandalorian_s0{s}e0{e}", "EPISODE", 2400))
        TYTULY.append((f"EP#ahsoka_s0{s}e0{e}", "EPISODE", 2520))
        TYTULY.append((f"EP#loki_s0{s}e0{e}", "EPISODE", 2700))
for e in range(1, 21):
    TYTULY.append((f"EP#bluey_s01e{e:02d}", "EPISODE", 420))

TYTULY_DO_OGLADANIA = [t for t in TYTULY if t[1] != "SERIES"]  # serii sie nie oglada, tylko odcinki
TERAZ = datetime.now(timezone.utc)


def iso(dt):
    """Data jako tekst ISO 8601, np. 2025-10-19T21:14:03Z."""
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def losowa_data(dni_wstecz):
    return TERAZ - timedelta(seconds=random.randint(0, dni_wstecz * 24 * 3600))


# ---------- 1) Accounts ----------
accounts = []
for i in range(N):
    imie, nazwisko = random.choice(IMIONA), random.choice(NAZWISKA)
    accounts.append({
        "AccountID": f"ACC#{1001 + i}",
        "Email": f"{imie.lower()}.{nazwisko.lower()}{1001 + i}@example.com",
        "FullName": f"{imie} {nazwisko}",
        "Country": random.choice(KRAJE),
        "CreatedAt": iso(losowa_data(900)),
        "Status": random.choice(STATUSY),
    })

# ---------- 2) Profiles ----------
profiles = []
for i in range(N):
    konto = random.choice(accounts)
    nazwa = random.choice(NAZWY_PROFILI)
    dzieciecy = nazwa in ("Kids", "Junior")
    profil = {
        "ProfileID": f"PROF#p{i + 1}",
        "AccountID": konto["AccountID"],
        "DisplayName": nazwa,
        "MaturityRating": "7+" if dzieciecy else random.choice(["13+", "16+", "18+"]),
        "Language": random.choice(JEZYKI),
        "Avatar": random.choice(AVATARY),
    }
    if dzieciecy:
        profil["KidsMode"] = True
    profiles.append(profil)

# ---------- 3) Sessions ----------
sessions = []
for i in range(N):
    profil = random.choice(profiles)
    wydana = losowa_data(5)
    wygasa = wydana + timedelta(days=30)   # sesja wazna 30 dni (TTL)
    urzadzenie = random.choice(URZADZENIA)
    sessions.append({
        "SessionID": f"SESS#{i + 1:05d}",
        "AccountID": profil["AccountID"],
        "ProfileID": profil["ProfileID"],
        "DeviceID": f"{urzadzenie}-{random.randint(1000, 9999)}",
        "IssuedAt": iso(wydana),
        "ExpiresAt": int(wygasa.timestamp()),   # liczba (epoch) - wymagane przez TTL
        "IP": f"{random.randint(1, 223)}.{random.randint(0, 255)}."
              f"{random.randint(0, 255)}.{random.randint(1, 254)}",
        "Region": random.choice(REGIONY_AWS),
    })

# ---------- 4) PlaybackEvents ----------
playback = []
uzyte_klucze = set()
while len(playback) < N:
    profil = random.choice(profiles)
    watched_at = iso(losowa_data(180))
    klucz = (profil["ProfileID"], watched_at)
    if klucz in uzyte_klucze:          # klucz (ProfileID + WatchedAt) musi byc unikalny
        continue
    uzyte_klucze.add(klucz)
    content_id, content_type, dlugosc = random.choice(TYTULY_DO_OGLADANIA)
    ukonczony = random.random() < 0.4
    playback.append({
        "ProfileID": profil["ProfileID"],
        "WatchedAt": watched_at,
        "AccountID": profil["AccountID"],
        "ContentID": content_id,
        "ContentType": content_type,
        "PositionSeconds": dlugosc if ukonczony else random.randint(60, dlugosc - 60),
        "DurationSeconds": dlugosc,
        "Completed": ukonczony,
        "DeviceID": f"{random.choice(URZADZENIA)}-{random.randint(1000, 9999)}",
    })

# ---------- 5) MyList ----------
mylist = []
uzyte_klucze = set()
while len(mylist) < N:
    profil = random.choice(profiles)
    content_id = random.choice(TYTULY)[0]
    klucz = (profil["ProfileID"], content_id)
    if klucz in uzyte_klucze:          # klucz (ProfileID + ContentID) musi byc unikalny
        continue
    uzyte_klucze.add(klucz)
    dodano = losowa_data(120)
    zaktualizowano = dodano + timedelta(seconds=random.randint(0, 30 * 24 * 3600))
    if zaktualizowano > TERAZ:
        zaktualizowano = TERAZ
    pozycja = {
        "ProfileID": profil["ProfileID"],
        "ContentID": content_id,
        "AddedAt": iso(dodano),
        "UpdatedAt": iso(zaktualizowano),
    }
    if random.random() < 0.2:
        pozycja["Notes"] = random.choice(["Favorite", "Watch later", "For kids", "Rewatch"])
    mylist.append(pozycja)


# ---------- zapis do DynamoDB ----------
def zapisz(nazwa_tabeli, rekordy):
    tabela = dynamodb.Table(nazwa_tabeli)
    # batch_writer wysyla rekordy paczkami po 25 i sam ponawia nieudane zapisy
    with tabela.batch_writer() as batch:
        for r in rekordy:
            batch.put_item(Item=r)
    print(f"{nazwa_tabeli}: zapisano {len(rekordy)} rekordow")


zapisz("Accounts", accounts)
zapisz("Profiles", profiles)
zapisz("Sessions", sessions)
zapisz("PlaybackEvents", playback)
zapisz("MyList", mylist)
print("Gotowe!")
