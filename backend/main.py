import json
import os
import sqlite3
from datetime import datetime, timezone
from typing import List, Optional
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

DB_PATH = os.getenv("DB_PATH", "/app/data/golf.db")

app = FastAPI(title="Golf Caddy PWA API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def get_db():
    conn = sqlite3.connect(DB_PATH, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL;")
    conn.execute("PRAGMA foreign_keys=ON;")
    return conn


def round_half_up(x: float) -> int:
    return int(x + 0.5) if x >= 0 else int(x - 0.5)


def compute_playing_handicap(exact_hcp: float, slope: int, course_rating: float, par_total: int) -> int:
    # Fórmula oficial WHS: Hándicap de Juego = ROUND(HCP * (Slope / 113) + (CR - Par))
    raw = exact_hcp * (slope / 113.0) + (course_rating - par_total)
    return round_half_up(raw)


def strokes_received_for_hole(playing_hcp: int, stroke_index: int) -> int:
    if playing_hcp >= 0:
        base = playing_hcp // 18
        rem = playing_hcp % 18
        return base + (1 if stroke_index <= rem else 0)
    else:
        abs_hcp = abs(playing_hcp)
        base = abs_hcp // 18
        rem = abs_hcp % 18
        return -(base + (1 if stroke_index > (18 - rem) else 0))


def stableford_points(score: int, par: int, strokes_received: int) -> int:
    net_score = score - strokes_received
    diff = net_score - par
    return max(0, 2 - diff)


def score_category(diff: int) -> str:
    if diff <= -2:
        return "eagle_or_better"
    elif diff == -1:
        return "birdie"
    elif diff == 0:
        return "par"
    elif diff == 1:
        return "bogey"
    elif diff == 2:
        return "double_bogey"
    else:
        return "triple_plus"


# Tarjetas reales verificadas desde Amarillas
DEFAULT_COURSES = [
    {
        "name": "El Encín Golf (Amarillas)",
        "tee_name": "Amarillas",
        "slope": 131,
        "course_rating": 71.7,
        "pars": [5, 4, 3, 5, 3, 4, 4, 4, 4, 4, 5, 3, 4, 4, 4, 3, 4, 5],
        "distances": [456, 381, 174, 502, 198, 369, 405, 348, 418, 368, 466, 172, 373, 398, 383, 160, 401, 481],
        "stroke_indexes": [15, 5, 11, 9, 7, 13, 3, 17, 1, 18, 8, 16, 10, 4, 14, 12, 2, 6],
    },
    {
        "name": "Golf Santander (Amarillas)",
        "tee_name": "Amarillas",
        "slope": 138,
        "course_rating": 71.3,
        "pars": [5, 4, 3, 4, 5, 4, 3, 4, 4, 4, 3, 5, 4, 4, 4, 4, 3, 5],
        "distances": [465, 365, 155, 366, 449, 281, 126, 353, 301, 358, 142, 512, 331, 337, 328, 342, 126, 470],
        "stroke_indexes": [8, 4, 18, 2, 6, 16, 12, 10, 14, 3, 17, 1, 15, 7, 5, 11, 9, 13],
    },
    {
        "name": "Centro Nacional de Golf (Amarillas)",
        "tee_name": "Amarillas",
        "slope": 127,
        "course_rating": 69.2,
        "pars": [5, 4, 3, 4, 5, 4, 4, 4, 3, 5, 4, 4, 4, 3, 4, 5, 3, 4],
        "distances": [476, 340, 145, 336, 432, 306, 310, 340, 136, 405, 352, 328, 296, 166, 348, 430, 150, 336],
        "stroke_indexes": [4, 10, 18, 6, 2, 12, 14, 8, 16, 3, 9, 5, 13, 17, 11, 1, 15, 7],
    },
    {
        "name": "El Robledal Golf (Amarillas)",
        "tee_name": "Amarillas",
        "slope": 129,
        "course_rating": 68.8,
        "pars": [4, 3, 5, 4, 3, 4, 4, 5, 3, 4, 3, 4, 4, 5, 4, 4, 3, 5],
        "distances": [284, 165, 462, 335, 158, 304, 378, 510, 128, 359, 199, 308, 334, 486, 285, 363, 146, 441],
        "stroke_indexes": [13, 15, 1, 9, 7, 11, 5, 3, 17, 6, 8, 16, 14, 4, 12, 10, 18, 2],
    },
    {
        "name": "Olivar de la Hinojosa (Amarillas)",
        "tee_name": "Amarillas",
        "slope": 130,
        "course_rating": 71.5,
        "pars": [4, 5, 4, 4, 3, 4, 5, 3, 4, 4, 3, 5, 3, 4, 4, 4, 5, 4],
        "distances": [382, 459, 301, 302, 146, 373, 478, 172, 349, 403, 182, 471, 150, 387, 286, 376, 476, 270],
        "stroke_indexes": [5, 9, 13, 15, 17, 3, 7, 11, 1, 4, 14, 6, 18, 2, 16, 8, 12, 10],
    },
    {
        "name": "Negralejo Golf - Campo Largo (Amarillas)",
        "tee_name": "Amarillas",
        "slope": 71,
        "course_rating": 54.6,
        "pars": [3, 3, 3, 3, 3, 3, 4, 3, 4, 3, 3, 3, 3, 3, 3, 4, 3, 4],
        "distances": [80, 85, 134, 165, 143, 104, 298, 71, 235, 80, 85, 134, 165, 143, 104, 298, 71, 235],
        "stroke_indexes": [11, 7, 1, 2, 3, 9, 17, 12, 13, 14, 8, 4, 5, 6, 10, 18, 16, 15],
    },
    {
        "name": "Navarrevisca - Las Eras (Amarillas, 9h x2)",
        "tee_name": "Amarillas",
        "slope": 98,
        "course_rating": 59.6,
        "pars": [3, 4, 3, 3, 3, 3, 3, 3, 3, 3, 4, 3, 3, 3, 3, 3, 3, 3],
        "distances": [178, 209, 160, 150, 178, 157, 195, 153, 91, 178, 209, 160, 150, 178, 157, 195, 153, 91],
        "stroke_indexes": [5, 11, 7, 15, 1, 13, 3, 9, 17, 6, 12, 8, 16, 2, 14, 4, 10, 18],
    },
]

DEFAULT_DISTANCES_FALLBACK = [350, 350, 150, 470, 380, 350, 155, 370, 465, 360, 150, 380, 475, 375, 350, 155, 370, 470]


def init_db():
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    conn = get_db()
    with conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS courses (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL UNIQUE,
                tee_name TEXT NOT NULL DEFAULT 'Amarillas',
                slope INTEGER NOT NULL DEFAULT 113,
                course_rating REAL NOT NULL DEFAULT 72.0,
                pars_json TEXT NOT NULL,
                distances_json TEXT NOT NULL,
                si_json TEXT NOT NULL,
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS rounds (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                course_id INTEGER,
                course_name TEXT NOT NULL,
                tee_name TEXT NOT NULL DEFAULT 'Amarillas',
                exact_hcp REAL NOT NULL DEFAULT 22.0,
                slope INTEGER NOT NULL DEFAULT 113,
                course_rating REAL NOT NULL DEFAULT 72.0,
                playing_hcp INTEGER NOT NULL DEFAULT 22,
                pars_json TEXT NOT NULL,
                distances_json TEXT NOT NULL,
                si_json TEXT NOT NULL,
                round_date TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'active',
                closed_at TEXT,
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS shots (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                client_uuid TEXT UNIQUE,
                round_id INTEGER NOT NULL,
                hole INTEGER NOT NULL,
                shot_number INTEGER NOT NULL,
                club TEXT NOT NULL,
                distance_m INTEGER,
                source TEXT DEFAULT 'watch',
                lat REAL,
                lon REAL,
                accuracy_m REAL,
                quality TEXT NOT NULL DEFAULT 'good',
                fairway_hit INTEGER,
                penalty_strokes INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                FOREIGN KEY (round_id) REFERENCES rounds(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS hole_stats (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                round_id INTEGER NOT NULL,
                hole INTEGER NOT NULL,
                par INTEGER NOT NULL,
                stroke_index INTEGER NOT NULL DEFAULT 18,
                strokes_received INTEGER NOT NULL DEFAULT 0,
                gir INTEGER NOT NULL,
                fairway_hit INTEGER,
                putts INTEGER NOT NULL,
                approaches INTEGER NOT NULL,
                penalties INTEGER NOT NULL DEFAULT 0,
                score INTEGER NOT NULL,
                stableford_pts INTEGER NOT NULL DEFAULT 0,
                updated_at TEXT NOT NULL,
                UNIQUE(round_id, hole),
                FOREIGN KEY (round_id) REFERENCES rounds(id) ON DELETE CASCADE
            );
            """
        )

        default_dist_str = json.dumps(DEFAULT_DISTANCES_FALLBACK)
        c_cols = [r["name"] for r in conn.execute("PRAGMA table_info(courses)").fetchall()]
        if "distances_json" not in c_cols:
            conn.execute(f"ALTER TABLE courses ADD COLUMN distances_json TEXT NOT NULL DEFAULT '{default_dist_str}'")

        r_cols = [r["name"] for r in conn.execute("PRAGMA table_info(rounds)").fetchall()]
        default_pars_str = json.dumps([4, 4, 3, 5, 4, 4, 3, 4, 5, 4, 3, 4, 5, 4, 4, 3, 4, 5])
        default_si_str = json.dumps(list(range(1, 19)))
        migrations_rounds = [
            ("course_id", "INTEGER"),
            ("tee_name", "TEXT NOT NULL DEFAULT 'Amarillas'"),
            ("exact_hcp", "REAL NOT NULL DEFAULT 22.0"),
            ("slope", "INTEGER NOT NULL DEFAULT 113"),
            ("course_rating", "REAL NOT NULL DEFAULT 72.0"),
            ("playing_hcp", "INTEGER NOT NULL DEFAULT 22"),
            ("pars_json", f"TEXT NOT NULL DEFAULT '{default_pars_str}'"),
            ("distances_json", f"TEXT NOT NULL DEFAULT '{default_dist_str}'"),
            ("si_json", f"TEXT NOT NULL DEFAULT '{default_si_str}'"),
            ("status", "TEXT NOT NULL DEFAULT 'active'"),
            ("closed_at", "TEXT"),
        ]
        for col, col_def in migrations_rounds:
            if col not in r_cols:
                conn.execute(f"ALTER TABLE rounds ADD COLUMN {col} {col_def}")

        s_cols = [r["name"] for r in conn.execute("PRAGMA table_info(shots)").fetchall()]
        migrations_shots = [
            ("fairway_hit", "INTEGER"),
            ("penalty_strokes", "INTEGER NOT NULL DEFAULT 0"),
        ]
        for col, col_def in migrations_shots:
            if col not in s_cols:
                conn.execute(f"ALTER TABLE shots ADD COLUMN {col} {col_def}")

        conn.execute("UPDATE shots SET quality = 'miss' WHERE quality = 'ok'")

        h_cols = [r["name"] for r in conn.execute("PRAGMA table_info(hole_stats)").fetchall()]
        migrations_holes = [
            ("stroke_index", "INTEGER NOT NULL DEFAULT 18"),
            ("strokes_received", "INTEGER NOT NULL DEFAULT 0"),
            ("fairway_hit", "INTEGER"),
            ("penalties", "INTEGER NOT NULL DEFAULT 0"),
            ("stableford_pts", "INTEGER NOT NULL DEFAULT 0"),
        ]
        for col, col_def in migrations_holes:
            if col not in h_cols:
                conn.execute(f"ALTER TABLE hole_stats ADD COLUMN {col} {col_def}")

        conn.execute(
            "INSERT OR IGNORE INTO settings (key, value) VALUES ('exact_hcp', '22.0')"
        )

        now = utc_now_iso()
        for c in DEFAULT_COURSES:
            conn.execute(
                """INSERT OR IGNORE INTO courses (name, tee_name, slope, course_rating, pars_json, distances_json, si_json, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    c["name"],
                    c["tee_name"],
                    c["slope"],
                    c["course_rating"],
                    json.dumps(c["pars"]),
                    json.dumps(c["distances"]),
                    json.dumps(c["stroke_indexes"]),
                    now,
                ),
            )
    conn.close()


@app.on_event("startup")
def startup_event():
    init_db()


class SettingsUpdate(BaseModel):
    exact_hcp: float


class CourseCreate(BaseModel):
    name: str
    tee_name: str = "Amarillas"
    slope: int = 113
    course_rating: float = 72.0
    pars: List[int]
    distances: Optional[List[int]] = None
    stroke_indexes: List[int]


class CourseUpdate(BaseModel):
    name: str
    tee_name: str = "Amarillas"
    slope: int = 113
    course_rating: float = 72.0
    pars: List[int]
    distances: Optional[List[int]] = None
    stroke_indexes: List[int]


class RoundCreate(BaseModel):
    course_id: Optional[int] = None
    course_name: Optional[str] = None
    tee_name: str = "Amarillas"
    exact_hcp: Optional[float] = None
    slope: Optional[int] = None
    course_rating: Optional[float] = None
    pars: Optional[List[int]] = None
    distances: Optional[List[int]] = None
    stroke_indexes: Optional[List[int]] = None
    round_date: Optional[str] = None


class ShotCreate(BaseModel):
    client_uuid: str
    round_id: int
    hole: int
    shot_number: int
    club: str
    distance_m: Optional[int] = None
    source: str = "watch"
    lat: Optional[float] = None
    lon: Optional[float] = None
    accuracy_m: Optional[float] = None
    quality: str = "good"
    fairway_hit: Optional[bool] = None
    penalty_strokes: int = 0
    created_at: Optional[str] = None


class HoleStatCreate(BaseModel):
    round_id: int
    hole: int
    par: int
    gir: bool
    fairway_hit: Optional[bool] = None
    putts: int
    approaches: int
    penalties: int = 0
    score: int


def serialize_course(row) -> dict:
    d = dict(row)
    d["pars"] = json.loads(d.pop("pars_json"))
    d["distances"] = json.loads(d.pop("distances_json"))
    d["stroke_indexes"] = json.loads(d.pop("si_json"))
    d["par_total"] = sum(d["pars"])
    d["distance_total"] = sum(d["distances"])
    return d


def serialize_round(row) -> dict:
    d = dict(row)
    d["pars"] = json.loads(d.pop("pars_json"))
    d["distances"] = json.loads(d.pop("distances_json"))
    d["stroke_indexes"] = json.loads(d.pop("si_json"))
    d["par_course_total"] = sum(d["pars"])
    d["distance_course_total"] = sum(d["distances"])
    d["strokes_per_hole"] = [
        strokes_received_for_hole(d["playing_hcp"], si) for si in d["stroke_indexes"]
    ]
    return d


@app.get("/api/health")
def health():
    return {"status": "ok"}


@app.get("/api/settings")
def get_settings():
    conn = get_db()
    row = conn.execute("SELECT value FROM settings WHERE key = 'exact_hcp'").fetchone()
    conn.close()
    return {"exact_hcp": float(row["value"]) if row else 22.0}


@app.post("/api/settings")
def update_settings(payload: SettingsUpdate):
    conn = get_db()
    with conn:
        conn.execute(
            "INSERT INTO settings (key, value) VALUES ('exact_hcp', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            (str(round(payload.exact_hcp, 1)),),
        )
    conn.close()
    return {"exact_hcp": round(payload.exact_hcp, 1)}


@app.get("/api/courses")
def list_courses():
    conn = get_db()
    rows = conn.execute("SELECT * FROM courses ORDER BY id ASC").fetchall()
    conn.close()
    return [serialize_course(r) for r in rows]


@app.post("/api/courses")
def create_course(payload: CourseCreate):
    if len(payload.pars) != 18 or len(payload.stroke_indexes) != 18:
        raise HTTPException(status_code=400, detail="Debes indicar exactamente 18 pares y 18 hándicaps de hoyo.")
    dists = payload.distances if payload.distances and len(payload.distances) == 18 else DEFAULT_DISTANCES_FALLBACK
    if sorted(payload.stroke_indexes) != list(range(1, 19)):
        raise HTTPException(status_code=400, detail="Los hándicaps de hoyo (Stroke Index) deben ser los números del 1 al 18 sin repetir.")

    conn = get_db()
    now = utc_now_iso()
    try:
        with conn:
            cur = conn.execute(
                """INSERT INTO courses (name, tee_name, slope, course_rating, pars_json, distances_json, si_json, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    payload.name.strip() or "Campo Personalizado",
                    payload.tee_name.strip() or "Amarillas",
                    payload.slope,
                    payload.course_rating,
                    json.dumps(payload.pars),
                    json.dumps(dists),
                    json.dumps(payload.stroke_indexes),
                    now,
                ),
            )
            cid = cur.lastrowid
    except sqlite3.IntegrityError:
        conn.close()
        raise HTTPException(status_code=400, detail="Ya existe un campo con ese nombre.")
    row = conn.execute("SELECT * FROM courses WHERE id = ?", (cid,)).fetchone()
    conn.close()
    return serialize_course(row)


@app.put("/api/courses/{course_id}")
def update_course(course_id: int, payload: CourseUpdate):
    if len(payload.pars) != 18 or len(payload.stroke_indexes) != 18:
        raise HTTPException(status_code=400, detail="Debes indicar exactamente 18 pares y 18 hándicaps de hoyo.")
    dists = payload.distances if payload.distances and len(payload.distances) == 18 else DEFAULT_DISTANCES_FALLBACK
    if sorted(payload.stroke_indexes) != list(range(1, 19)):
        raise HTTPException(status_code=400, detail="Los hándicaps de hoyo (Stroke Index) deben ser los números del 1 al 18 sin repetir.")

    conn = get_db()
    with conn:
        conn.execute(
            """UPDATE courses
               SET name = ?, tee_name = ?, slope = ?, course_rating = ?, pars_json = ?, distances_json = ?, si_json = ?
               WHERE id = ?""",
            (
                payload.name.strip(),
                payload.tee_name.strip() or "Amarillas",
                payload.slope,
                payload.course_rating,
                json.dumps(payload.pars),
                json.dumps(dists),
                json.dumps(payload.stroke_indexes),
                course_id,
            ),
        )
    row = conn.execute("SELECT * FROM courses WHERE id = ?", (course_id,)).fetchone()
    conn.close()
    if not row:
        raise HTTPException(status_code=404, detail="Campo no encontrado")
    return serialize_course(row)


@app.delete("/api/courses/{course_id}")
def delete_course(course_id: int):
    conn = get_db()
    with conn:
        conn.execute("DELETE FROM courses WHERE id = ?", (course_id,))
    conn.close()
    return {"deleted": True}


@app.get("/api/rounds")
def list_rounds():
    conn = get_db()
    rows = conn.execute(
        """
        SELECT r.*,
               (SELECT COALESCE(SUM(1 + COALESCE(s.penalty_strokes, 0)), 0) FROM shots s WHERE s.round_id = r.id) AS total_shots,
               (SELECT COUNT(*) FROM hole_stats h WHERE h.round_id = r.id) AS holes_closed,
               (SELECT COALESCE(SUM(h.score), 0) FROM hole_stats h WHERE h.round_id = r.id) AS total_score,
               (SELECT COALESCE(SUM(h.par), 0) FROM hole_stats h WHERE h.round_id = r.id) AS total_par,
               (SELECT COALESCE(SUM(h.stableford_pts), 0) FROM hole_stats h WHERE h.round_id = r.id) AS total_stableford
        FROM rounds r
        ORDER BY r.id DESC
        """
    ).fetchall()
    conn.close()
    return [serialize_round(r) for r in rows]


@app.post("/api/rounds")
def create_round(payload: RoundCreate):
    conn = get_db()
    hcp_row = conn.execute("SELECT value FROM settings WHERE key = 'exact_hcp'").fetchone()
    default_hcp = float(hcp_row["value"]) if hcp_row else 22.0
    exact_hcp = payload.exact_hcp if payload.exact_hcp is not None else default_hcp

    if payload.course_id is not None:
        c_row = conn.execute("SELECT * FROM courses WHERE id = ?", (payload.course_id,)).fetchone()
        if not c_row:
            conn.close()
            raise HTTPException(status_code=404, detail="Campo no encontrado")
        course_name = payload.course_name or c_row["name"]
        tee_name = c_row["tee_name"]
        slope = payload.slope if payload.slope is not None else c_row["slope"]
        course_rating = payload.course_rating if payload.course_rating is not None else c_row["course_rating"]
        pars = payload.pars or json.loads(c_row["pars_json"])
        dists = payload.distances or json.loads(c_row["distances_json"])
        sis = payload.stroke_indexes or json.loads(c_row["si_json"])
    else:
        course_name = (payload.course_name or "Vuelta Local").strip()
        tee_name = payload.tee_name
        slope = payload.slope or 113
        course_rating = payload.course_rating or 72.0
        pars = payload.pars or [4, 4, 3, 5, 4, 4, 3, 4, 5, 4, 3, 4, 5, 4, 4, 3, 4, 5]
        dists = payload.distances or DEFAULT_DISTANCES_FALLBACK
        sis = payload.stroke_indexes or list(range(1, 19))

    par_total = sum(pars)
    playing_hcp = compute_playing_handicap(exact_hcp, slope, course_rating, par_total)
    r_date = payload.round_date or datetime.now().strftime("%Y-%m-%d")
    now = utc_now_iso()

    with conn:
        cur = conn.execute(
            """INSERT INTO rounds
               (course_id, course_name, tee_name, exact_hcp, slope, course_rating, playing_hcp, pars_json, distances_json, si_json, round_date, status, created_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'active', ?)""",
            (
                payload.course_id,
                course_name,
                tee_name,
                exact_hcp,
                slope,
                course_rating,
                playing_hcp,
                json.dumps(pars),
                json.dumps(dists),
                json.dumps(sis),
                r_date,
                now,
            ),
        )
        round_id = cur.lastrowid

    row = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
    conn.close()
    return serialize_round(row)


@app.post("/api/rounds/{round_id}/close")
def close_round(round_id: int):
    conn = get_db()
    rnd = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
    if not rnd:
        conn.close()
        raise HTTPException(status_code=404, detail="Ronda no encontrada")
    now = utc_now_iso()
    with conn:
        conn.execute("UPDATE rounds SET status = 'closed', closed_at = ? WHERE id = ?", (now, round_id))
    row = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
    conn.close()
    return serialize_round(row)


@app.post("/api/rounds/{round_id}/reopen")
def reopen_round(round_id: int):
    conn = get_db()
    with conn:
        conn.execute("UPDATE rounds SET status = 'active', closed_at = NULL WHERE id = ?", (round_id,))
    row = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
    conn.close()
    return serialize_round(row)


@app.delete("/api/rounds/{round_id}")
def delete_round(round_id: int):
    conn = get_db()
    with conn:
        conn.execute("DELETE FROM rounds WHERE id = ?", (round_id,))
    conn.close()
    return {"deleted": True, "round_id": round_id}


@app.get("/api/rounds/{round_id}")
def get_round_detail(round_id: int):
    conn = get_db()
    rnd = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
    if not rnd:
        conn.close()
        raise HTTPException(status_code=404, detail="Ronda no encontrada")
    shots = conn.execute(
        "SELECT * FROM shots WHERE round_id = ? ORDER BY hole ASC, shot_number ASC, id ASC",
        (round_id,),
    ).fetchall()
    holes = conn.execute(
        "SELECT * FROM hole_stats WHERE round_id = ? ORDER BY hole ASC",
        (round_id,),
    ).fetchall()
    conn.close()
    return {
        "round": serialize_round(rnd),
        "shots": [dict(s) for s in shots],
        "hole_stats": [dict(h) for h in holes],
    }


@app.post("/api/shots")
def add_shot(payload: ShotCreate):
    conn = get_db()
    now = payload.created_at or utc_now_iso()
    qual = "good" if payload.quality == "good" else "miss"
    fw_val = None
    if payload.club == "Dr" and payload.fairway_hit is not None:
        fw_val = 1 if payload.fairway_hit else 0
    pen_val = max(0, min(4, int(payload.penalty_strokes or 0)))

    dist_val = payload.distance_m if (qual == "good" and payload.distance_m and payload.distance_m > 0) else None

    with conn:
        conn.execute(
            """
            INSERT OR IGNORE INTO shots
            (client_uuid, round_id, hole, shot_number, club, distance_m, source, lat, lon, accuracy_m, quality, fairway_hit, penalty_strokes, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                payload.client_uuid,
                payload.round_id,
                payload.hole,
                payload.shot_number,
                payload.club,
                dist_val,
                payload.source,
                payload.lat,
                payload.lon,
                payload.accuracy_m,
                qual,
                fw_val,
                pen_val,
                now,
            ),
        )
    row = conn.execute("SELECT * FROM shots WHERE client_uuid = ?", (payload.client_uuid,)).fetchone()
    conn.close()
    return dict(row)


@app.delete("/api/shots/{client_uuid}")
def delete_shot(client_uuid: str):
    conn = get_db()
    with conn:
        conn.execute("DELETE FROM shots WHERE client_uuid = ?", (client_uuid,))
    conn.close()
    return {"deleted": True}


@app.post("/api/hole-stats")
def upsert_hole_stat(payload: HoleStatCreate):
    conn = get_db()
    rnd = conn.execute("SELECT * FROM rounds WHERE id = ?", (payload.round_id,)).fetchone()
    if not rnd:
        conn.close()
        raise HTTPException(status_code=404, detail="Ronda no encontrada")

    sis = json.loads(rnd["si_json"])
    si = sis[payload.hole - 1] if 1 <= payload.hole <= len(sis) else payload.hole
    strokes_rec = strokes_received_for_hole(rnd["playing_hcp"], si)
    stb_pts = stableford_points(payload.score, payload.par, strokes_rec)
    pen_val = max(0, int(payload.penalties or 0))
    fw_val = None if payload.fairway_hit is None else (1 if payload.fairway_hit else 0)
    now = utc_now_iso()

    with conn:
        conn.execute(
            """
            INSERT INTO hole_stats
            (round_id, hole, par, stroke_index, strokes_received, gir, fairway_hit, putts, approaches, penalties, score, stableford_pts, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(round_id, hole) DO UPDATE SET
                par=excluded.par,
                stroke_index=excluded.stroke_index,
                strokes_received=excluded.strokes_received,
                gir=excluded.gir,
                fairway_hit=excluded.fairway_hit,
                putts=excluded.putts,
                approaches=excluded.approaches,
                penalties=excluded.penalties,
                score=excluded.score,
                stableford_pts=excluded.stableford_pts,
                updated_at=excluded.updated_at
            """,
            (
                payload.round_id,
                payload.hole,
                payload.par,
                si,
                strokes_rec,
                1 if payload.gir else 0,
                fw_val,
                payload.putts,
                payload.approaches,
                pen_val,
                payload.score,
                stb_pts,
                now,
            ),
        )
    row = conn.execute(
        "SELECT * FROM hole_stats WHERE round_id = ? AND hole = ?",
        (payload.round_id, payload.hole),
    ).fetchone()
    conn.close()
    return dict(row)


@app.get("/api/stats/summary")
def stats_summary(round_id: Optional[int] = None):
    conn = get_db()

    club_query = """
        SELECT club,
               COUNT(*) AS count,
               ROUND(AVG(distance_m), 1) AS avg_m,
               MAX(distance_m) AS max_m,
               MIN(distance_m) AS min_m
        FROM shots
        WHERE distance_m IS NOT NULL AND distance_m > 0 AND club != 'Putt' AND quality = 'good'
    """
    params = []
    if round_id is not None:
        club_query += " AND round_id = ?"
        params.append(round_id)
    club_query += " GROUP BY club"
    club_rows = [dict(r) for r in conn.execute(club_query, params).fetchall()]

    fw_shot_query = """
        SELECT round_id, hole, fairway_hit
        FROM shots
        WHERE club = 'Dr' AND fairway_hit IS NOT NULL
    """
    fw_shot_params = []
    if round_id is not None:
        fw_shot_query += " AND round_id = ?"
        fw_shot_params.append(round_id)
    fw_shots = conn.execute(fw_shot_query, fw_shot_params).fetchall()

    fw_hole_query = """
        SELECT round_id, hole, fairway_hit
        FROM hole_stats
        WHERE fairway_hit IS NOT NULL
    """
    fw_hole_params = []
    if round_id is not None:
        fw_hole_query += " AND round_id = ?"
        fw_hole_params.append(round_id)
    fw_holes = conn.execute(fw_hole_query, fw_hole_params).fetchall()

    fw_map = {}
    for r in fw_shots:
        fw_map[(r["round_id"], r["hole"])] = int(r["fairway_hit"])
    for r in fw_holes:
        fw_map[(r["round_id"], r["hole"])] = int(r["fairway_hit"])

    driver_total = len(fw_map)
    fairways_hit = sum(1 for v in fw_map.values() if v == 1)
    fir_pct = round((fairways_hit / driver_total) * 100, 1) if driver_total > 0 else None

    pen_query = "SELECT COALESCE(SUM(penalty_strokes), 0) AS total_pen FROM shots"
    pen_params = []
    if round_id is not None:
        pen_query += " WHERE round_id = ?"
        pen_params.append(round_id)
    shots_penalties = conn.execute(pen_query, pen_params).fetchone()["total_pen"] or 0

    hole_query = "SELECT * FROM hole_stats"
    h_params = []
    if round_id is not None:
        hole_query += " WHERE round_id = ?"
        h_params.append(round_id)
    hole_query += " ORDER BY round_id DESC, hole ASC"
    hole_rows = [dict(r) for r in conn.execute(hole_query, h_params).fetchall()]

    scratch_dist = {
        "eagle_or_better": 0,
        "birdie": 0,
        "par": 0,
        "bogey": 0,
        "double_bogey": 0,
        "triple_plus": 0,
    }
    net_dist = {
        "eagle_or_better": 0,
        "birdie": 0,
        "par": 0,
        "bogey": 0,
        "double_bogey": 0,
        "triple_plus": 0,
    }

    total_holes = len(hole_rows)
    if total_holes > 0:
        gir_count = sum(1 for h in hole_rows if h["gir"])
        total_putts = sum(h["putts"] for h in hole_rows)
        total_app = sum(h["approaches"] for h in hole_rows)
        total_penalties_holes = sum(h.get("penalties", 0) for h in hole_rows)
        total_score = sum(h["score"] for h in hole_rows)
        total_par = sum(h["par"] for h in hole_rows)
        total_net_score = sum(h["score"] - h["strokes_received"] for h in hole_rows)
        total_stableford = sum(h["stableford_pts"] for h in hole_rows)

        for h in hole_rows:
            s_diff = h["score"] - h["par"]
            n_diff = (h["score"] - h["strokes_received"]) - h["par"]
            scratch_dist[score_category(s_diff)] += 1
            net_dist[score_category(n_diff)] += 1

        missed_gir = [h for h in hole_rows if not h["gir"]]
        up_and_downs = sum(1 for h in missed_gir if h["score"] <= h["par"])
        overview = {
            "holes_count": total_holes,
            "gir_count": gir_count,
            "gir_pct": round((gir_count / total_holes) * 100, 1),
            "fir_hit": fairways_hit,
            "fir_total": driver_total,
            "fir_pct": fir_pct,
            "penalties_total": max(total_penalties_holes, shots_penalties),
            "putts_total": total_putts,
            "putts_avg": round(total_putts / total_holes, 2),
            "approaches_total": total_app,
            "approaches_avg": round(total_app / total_holes, 2),
            "score_total": total_score,
            "net_score_total": total_net_score,
            "par_total": total_par,
            "scratch_vs_par": total_score - total_par,
            "net_vs_par": total_net_score - total_par,
            "stableford_total": total_stableford,
            "stableford_avg_18": round((total_stableford / total_holes) * 18, 1),
            "up_down_pct": round((up_and_downs / len(missed_gir)) * 100, 1) if missed_gir else None,
        }
    else:
        overview = {
            "holes_count": 0,
            "gir_count": 0,
            "gir_pct": None,
            "fir_hit": fairways_hit,
            "fir_total": driver_total,
            "fir_pct": fir_pct,
            "penalties_total": shots_penalties,
            "putts_total": 0,
            "putts_avg": None,
            "approaches_total": 0,
            "approaches_avg": None,
            "score_total": 0,
            "net_score_total": 0,
            "par_total": 0,
            "scratch_vs_par": 0,
            "net_vs_par": 0,
            "stableford_total": 0,
            "stableford_avg_18": None,
            "up_down_pct": None,
        }

    round_meta = None
    if round_id is not None:
        r_row = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
        if r_row:
            round_meta = serialize_round(r_row)

    conn.close()
    return {
        "scope": "round" if round_id is not None else "all",
        "round_id": round_id,
        "round": round_meta,
        "overview": overview,
        "scratch_distribution": scratch_dist,
        "net_distribution": net_dist,
        "clubs": club_rows,
        "holes": hole_rows if round_id is not None else [],
    }




class RoundShotCreate(BaseModel):
    client_uuid: str
    hole: Optional[int] = None
    hole_number: Optional[int] = None
    shot_number: Optional[int] = None
    club: str
    distance_m: Optional[float] = None
    source: str = "ios"
    lat: Optional[float] = None
    lon: Optional[float] = None
    accuracy_m: Optional[float] = None
    quality: str = "good"
    fairway_hit: Optional[bool] = None
    penalty_strokes: int = 0
    created_at: Optional[str] = None


@app.post("/api/rounds/{round_id}/shots")
def add_round_shot(round_id: int, payload: RoundShotCreate):
    conn = get_db()
    rnd = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
    if not rnd:
        conn.close()
        raise HTTPException(status_code=404, detail="Ronda no encontrada")

    hole_val = payload.hole or payload.hole_number or 1
    shot_num = payload.shot_number
    if not shot_num:
        cnt = conn.execute(
            "SELECT COALESCE(MAX(shot_number), 0) + 1 AS next_num FROM shots WHERE round_id = ? AND hole = ?",
            (round_id, hole_val),
        ).fetchone()["next_num"]
        shot_num = int(cnt)

    dist_int = int(round(payload.distance_m)) if payload.distance_m is not None else None
    shot_payload = ShotCreate(
        client_uuid=payload.client_uuid,
        round_id=round_id,
        hole=hole_val,
        shot_number=shot_num,
        club=payload.club,
        distance_m=dist_int,
        source=payload.source,
        lat=payload.lat,
        lon=payload.lon,
        accuracy_m=payload.accuracy_m,
        quality=payload.quality,
        fairway_hit=payload.fairway_hit,
        penalty_strokes=payload.penalty_strokes,
        created_at=payload.created_at,
    )
    conn.close()
    res = add_shot(shot_payload)
    if isinstance(res, dict):
        res.setdefault("hole_number", res.get("hole", hole_val))
    return res


class RoundHoleClosePayload(BaseModel):
    hole_number: Optional[int] = None
    hole: Optional[int] = None
    par: Optional[int] = None
    strokes: Optional[int] = None
    score: Optional[int] = None
    putts: int = 0
    approaches: Optional[int] = None
    fairway_hit: Optional[bool] = None
    gir: bool = False
    penalty_strokes: int = 0
    penalties: Optional[int] = None


@app.post("/api/rounds/{round_id}/holes/{hole_number}")
def close_round_hole(round_id: int, hole_number: int, payload: RoundHoleClosePayload):
    conn = get_db()
    rnd = conn.execute("SELECT * FROM rounds WHERE id = ?", (round_id,)).fetchone()
    if not rnd:
        conn.close()
        raise HTTPException(status_code=404, detail="Ronda no encontrada")

    pars = json.loads(rnd["pars_json"])
    par_val = payload.par or (pars[hole_number - 1] if 1 <= hole_number <= len(pars) else 4)
    pen_val = payload.penalties if payload.penalties is not None else payload.penalty_strokes
    score_val = payload.score if payload.score is not None else (payload.strokes if payload.strokes is not None else par_val)
    app_val = payload.approaches if payload.approaches is not None else max(0, score_val - payload.putts)
    conn.close()

    return upsert_hole_stat(
        HoleStatCreate(
            round_id=round_id,
            hole=hole_number,
            par=par_val,
            gir=payload.gir,
            fairway_hit=payload.fairway_hit,
            putts=payload.putts,
            approaches=app_val,
            penalties=pen_val,
            score=score_val,
        )
    )


@app.get("/api/stats")
def stats_overview_endpoint(round_id: Optional[int] = None):
    summary = stats_summary(round_id=round_id)
    conn = get_db()
    if round_id is not None:
        total_rounds = conn.execute("SELECT COUNT(*) AS c FROM rounds WHERE id = ?", (round_id,)).fetchone()["c"]
        total_shots = conn.execute("SELECT COUNT(*) AS c FROM shots WHERE round_id = ?", (round_id,)).fetchone()["c"]
    else:
        total_rounds = conn.execute("SELECT COUNT(*) AS c FROM rounds").fetchone()["c"]
        total_shots = conn.execute("SELECT COUNT(*) AS c FROM shots").fetchone()["c"]
    conn.close()

    ov = summary.get("overview", {})
    clubs_mapped = [
        {
            "club": c["club"],
            "count": int(c["count"]),
            "avg_distance_m": float(c["avg_m"] or 0.0),
            "max_distance_m": float(c["max_m"]) if c.get("max_m") is not None else None,
            "min_distance_m": float(c["min_m"]) if c.get("min_m") is not None else None,
        }
        for c in summary.get("clubs", [])
    ]

    return {
        "total_rounds": int(total_rounds or 0),
        "total_shots": int(total_shots or 0),
        "fairway_pct": ov.get("fir_pct"),
        "gir_pct": ov.get("gir_pct"),
        "avg_putts_per_hole": ov.get("putts_avg"),
        "clubs": clubs_mapped,
        "summary": summary,
    }


app.mount("/", StaticFiles(directory="/app/frontend", html=True), name="frontend")
