import json, csv, random, os
from collections import Counter
from datetime import date, timedelta, datetime, timezone

# Two random streams:
#   random (seed 42)  -> drives every field that existed before. Unchanged, so old data is identical.
#   rng    (seed 2026) -> drives ONLY the new fields and their planted defects.
random.seed(42)
rng = random.Random(2026)

OUT = "poi_sample"
os.makedirs(OUT, exist_ok=True)

CATS = ["cafe", "restaurant", "hotel", "pharmacy", "school"]
BASES = ["Blue", "Green", "Royal", "City", "Sunrise", "Lotus", "Maple", "Grand", "Urban", "Silver"]
KINDS = {"cafe": "Cafe", "restaurant": "Kitchen", "hotel": "Inn", "pharmacy": "Pharmacy", "school": "Academy"}
FRENCH = {"Cafe": "Cafe", "Kitchen": "Cuisine", "Inn": "Auberge", "Pharmacy": "Pharmacie", "Academy": "Academie"}
LEGAL = ["Ltd", "LLC", "Pvt", "Inc"]
DUMMY = ["test", "asdf", "dummy poi", "xxx", "N/A"]
CITY = "Pune"
LAT0, LON0 = 18.50, 73.80

# New reference values
STATE, COUNTRY, LOCALE = "Maharashtra", "IN", "en-IN"
STREETS = ["MG Road", "FC Road", "JM Road", "Baner Road", "Aundh Road",
           "Karve Road", "Senapati Bapat Road", "Law College Road"]
HOURS = ["Mon-Fri 09:00-21:00", "Mon-Sat 10:00-20:00", "Mon-Sun 08:00-22:00", "Mon-Sun 07:00-23:00"]
NEW_FIELDS = ["locale", "street", "state", "country_code", "hours_str", "rating", "review_count", "photo_count"]


# ---------------------------------------------------------------- master (ground truth)

def new_master_fields():
    """Clean values for the new fields. Uses rng only."""
    return {
        "locale": LOCALE,
        "street": f"{rng.randint(1, 250)} {rng.choice(STREETS)}",
        "state": STATE,
        "country_code": COUNTRY,
        "hours_str": rng.choice(HOURS),
        "rating": round(rng.uniform(1.0, 5.0), 1),
        "review_count": rng.randint(0, 5000),
        "photo_count": rng.randint(0, 200),
    }


def make_master(n):
    rows = []
    for i in range(n):
        cat = random.choice(CATS)
        kind = KINDS[cat]
        name = f"{random.choice(BASES)} {kind} {random.randint(1, 60)}"
        row = {
            "master_id": i,
            "name": name,
            "category": cat,
            "lat": round(LAT0 + random.random() * 0.2, 6),
            "lon": round(LON0 + random.random() * 0.2, 6),
            "postcode": str(411000 + random.randint(1, 60)),
            "phone": "9" + "".join(str(random.randint(0, 9)) for _ in range(9)),
        }
        row.update(new_master_fields())
        rows.append(row)
    return rows


def status_fields(delivery_date):
    """Business status, closed date and reopen date, both as epoch seconds."""
    r = random.random()
    base = datetime(delivery_date.year, delivery_date.month, delivery_date.day, tzinfo=timezone.utc)
    if r < 0.85:
        return {"business_status": "open", "closed_epoch": None, "reopen_epoch": None}
    if r < 0.93:
        days_ago = random.choice([10, 30, 60, 85, 100, 150, 240])
        closed = int((base - timedelta(days=days_ago)).timestamp())
        return {"business_status": "closed", "closed_epoch": closed, "reopen_epoch": None}
    days_ago = random.choice([5, 20, 45, 80, 120, 200])
    closed = int((base - timedelta(days=days_ago)).timestamp())
    planned_days = random.choice([14, 30, 60, 90, 180])
    reopen = int((base - timedelta(days=days_ago) + timedelta(days=planned_days)).timestamp())
    return {"business_status": "temporarily_closed", "closed_epoch": closed, "reopen_epoch": reopen}


# ---------------------------------------------------------------- planted defects (rng only)

def plant_a_defects(x):
    """Supplier A defects on the new fields. Each rule is drawn independently."""
    if rng.random() < 0.03: x["locale"] = rng.choice(["en_IN", "EN-in", ""])
    if rng.random() < 0.05: x["street"] = CITY                       # city name instead of street
    if rng.random() < 0.02: x["state"] = None
    if rng.random() < 0.02: x["country_code"] = rng.choice(["India", "in"])
    if rng.random() < 0.05: x["hours_str"] = rng.choice(["open always", ""])
    if rng.random() < 0.03: x["rating"] = rng.choice([6.0, -1.0])
    if rng.random() < 0.02: x["review_count"] = -10
    if rng.random() < 0.02: x["photo_count"] = -5


def b_extra_fields(m):
    """Supplier B values for the new columns, with B's own defect profile."""
    x = {k: m[k] for k in ["street", "state", "country_code", "hours_str", "rating", "review_count", "photo_count"]}
    x["business_status"] = "open" if rng.random() < 0.9 else "closed"
    if rng.random() < 0.05: x["street"] = CITY
    if rng.random() < 0.02: x["state"] = ""
    if rng.random() < 0.02: x["country_code"] = "India"
    if rng.random() < 0.03: x["business_status"] = "OPEN"            # wrong case
    if rng.random() < 0.05: x["hours_str"] = ""
    if rng.random() < 0.03: x["rating"] = 7.5
    if rng.random() < 0.02: x["review_count"] = -1
    if rng.random() < 0.02: x["photo_count"] = -3
    return x


# ---------------------------------------------------------------- supplier A record

def supplier_a_record(m, delivery_date, with_errors):
    name = m["name"]
    kind = name.split()[1]
    names = [{"locale": "en", "value": name},
             {"locale": "fr", "value": name.replace(kind, FRENCH.get(kind, kind))}]
    lat, lon = m["lat"], m["lon"]
    if with_errors:
        r = random.random()
        if r < 0.03:
            names[0]["value"] = random.choice(DUMMY)
        elif r < 0.07:
            names[0]["value"] = name + " " + random.choice(LEGAL)
        elif r < 0.10:
            lat, lon = None, None
        elif r < 0.11:
            lat = 123.4
    rec = {
        "poi_id": f"A-{1000 + m['master_id']}",
        "names": names,
        "category": m["category"],
        "address": {"city": CITY, "postcode": m["postcode"]},
        "location": {"lat": lat, "lon": lon},
        "phone": m["phone"],
        "updated_at": delivery_date.isoformat(),
    }
    rec.update(status_fields(delivery_date))
    if random.random() < 0.15:
        del rec["address"]["postcode"]

    # New fields: base attributes in address, rich attributes at top level
    x = {k: m[k] for k in NEW_FIELDS}
    if with_errors:
        plant_a_defects(x)
    rec["locale"] = x["locale"]
    rec["address"]["street"] = x["street"]
    rec["address"]["state"] = x["state"]
    rec["address"]["country_code"] = x["country_code"]
    rec["hours_str"] = x["hours_str"]
    rec["rating"] = x["rating"]
    rec["review_count"] = x["review_count"]
    rec["photo_count"] = x["photo_count"]
    return rec


def write_jsonl(path, records):
    with open(path, "w", encoding="utf-8") as f:
        for r in records:
            f.write(json.dumps(r) + "\n")


# ---------------------------------------------------------------- defect summary (verify in Snowflake later)

CHECKS = {
    "locale_bad":          lambda d: "locale" in d and d["locale"] != LOCALE,
    "street_is_city":      lambda d: d.get("street") == CITY,
    "state_missing":       lambda d: "state" in d and not d["state"],
    "country_code_bad":    lambda d: "country_code" in d and d["country_code"] != COUNTRY,
    "status_wrong_case":   lambda d: d.get("business_status") == "OPEN",
    "hours_bad":           lambda d: d.get("hours_str") in ("", "open always"),
    "rating_out_of_range": lambda d: "rating" in d and not (1.0 <= d["rating"] <= 5.0),
    "review_negative":     lambda d: d.get("review_count", 0) < 0,
    "photo_negative":      lambda d: d.get("photo_count", 0) < 0,
}


def flatten_a(rec):
    a = rec["address"]
    return {"locale": rec["locale"], "street": a["street"], "state": a["state"],
            "country_code": a["country_code"], "business_status": rec["business_status"],
            "hours_str": rec["hours_str"], "rating": rec["rating"],
            "review_count": rec["review_count"], "photo_count": rec["photo_count"]}


def summarize(label, flat_rows):
    c = Counter()
    for d in flat_rows:
        for name, check in CHECKS.items():
            if check(d):
                c[name] += 1
    print(f"\n{label}: {len(flat_rows)} rows")
    for name in CHECKS:
        if c[name]:
            print(f"  {name:<22}{c[name]}")


# ---------------------------------------------------------------- build files

master = make_master(6000)
random.shuffle(master)

# Supplier A delivery 1: first 5000 masters, with planted errors
a_set = master[:5000]
d1 = date(2026, 11, 1)
a1 = [supplier_a_record(m, d1, True) for m in a_set]

# Planted self-duplicates: same place, new id, slightly jittered coordinates
for m in random.sample(a_set, 150):
    dup = supplier_a_record(m, d1, False)
    dup["poi_id"] = f"A-D{random.randint(10000, 99999)}"
    dup["location"]["lat"] = round(m["lat"] + 0.00002, 6)
    a1.append(dup)

# Repeated rows with the same poi_id and an older updated_at
for rec in random.sample(a1, 60):
    older = json.loads(json.dumps(rec))
    older["updated_at"] = (d1 - timedelta(days=30)).isoformat()
    a1.append(older)

random.shuffle(a1)
write_jsonl(f"{OUT}/supplier_a_delivery_1.jsonl", a1)

# Supplier A delivery 2: old records plus new ones plus changed ones
d2 = date(2026, 11, 15)
a2 = [json.loads(json.dumps(r)) for r in a1 if r["updated_at"] == d1.isoformat()]
for r in a2:
    r["updated_at"] = d2.isoformat()
changed = random.sample(range(len(a2)), 200)
for i in changed:
    a2[i]["names"][0]["value"] = a2[i]["names"][0]["value"] + " Plaza"
for m in master[5000:5300]:
    a2.append(supplier_a_record(m, d2, False))
random.shuffle(a2)
write_jsonl(f"{OUT}/supplier_a_delivery_2.jsonl", a2)

# Supplier B: CSV. New columns are APPENDED after the original 8 so old positions do not move.
b_set = master[2500:5500]
b_flat = []
with open(f"{OUT}/supplier_b.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["id", "title", "category", "city", "lat", "lon", "phone", "updated_at",
                "street", "state", "country_code", "business_status",
                "hours_str", "rating", "review_count", "photo_count"])
    for m in b_set:
        title = m["name"].lower() if random.random() < 0.3 else m["name"]
        lat = round(m["lat"] + random.uniform(-0.0003, 0.0003), 6)
        lon = round(m["lon"] + random.uniform(-0.0003, 0.0003), 6)
        phone = m["phone"] if random.random() < 0.9 else ""
        x = b_extra_fields(m)
        b_flat.append(x)
        w.writerow([f"B-{5000 + m['master_id']}", title, m["category"], CITY, lat, lon, phone, "2026-11-05",
                    x["street"], x["state"], x["country_code"], x["business_status"],
                    x["hours_str"], x["rating"], x["review_count"], x["photo_count"]])

# Production table: rich columns ~40% empty, so suppliers have gaps to fill (enrichment)
prod = master[1000:4000]
with open(f"{OUT}/production_poi.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["poi_id", "name", "category", "lat", "lon", "phone",
                "hours_str", "rating", "review_count", "photo_count"])
    for m in prod:
        def gap(v):
            return "" if rng.random() < 0.40 else v
        w.writerow([f"P-{m['master_id']}", m["name"], m["category"], m["lat"], m["lon"], m["phone"],
                    gap(m["hours_str"]), gap(m["rating"]), gap(m["review_count"]), gap(m["photo_count"])])

# Supplier priority table for survivorship
with open(f"{OUT}/supplier_priority.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["supplier", "name_rank", "phone_rank"])
    w.writerow(["A", 1, 2])
    w.writerow(["B", 2, 1])

# ---------------------------------------------------------------- reference files for Day 3 bronze tables

with open(f"{OUT}/delivery_metadata.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["delivery_id", "supplier_id", "supplier_name", "market_code",
                "received_date", "source_file_name", "load_batch_id"])
    w.writerow(["D1", "SUP_A", "Supplier A", "IN", "2026-11-01", "supplier_a_delivery_1.jsonl", "BATCH_20261101_01"])
    w.writerow(["D2", "SUP_A", "Supplier A", "IN", "2026-11-15", "supplier_a_delivery_2.jsonl", "BATCH_20261115_01"])
    w.writerow(["D3", "SUP_B", "Supplier B", "IN", "2026-11-05", "supplier_b.csv", "BATCH_20261105_01"])

with open(f"{OUT}/category_map.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["supplier_category", "category_id"])
    for c in CATS:
        w.writerow([c, f"CAT_{c.upper()}"])

with open(f"{OUT}/country_state_ref.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["country_code", "country_name", "state_name", "state_code"])
    w.writerow(["IN", "India", "Maharashtra", "MH"])
    w.writerow(["IN", "India", "Karnataka", "KA"])
    w.writerow(["IN", "India", "Delhi", "DL"])

# ---------------------------------------------------------------- planted-defect summary

summarize("supplier_a_delivery_1.jsonl", [flatten_a(r) for r in a1])
summarize("supplier_a_delivery_2.jsonl", [flatten_a(r) for r in a2])
summarize("supplier_b.csv", b_flat)
print("\nCreated files in", OUT)