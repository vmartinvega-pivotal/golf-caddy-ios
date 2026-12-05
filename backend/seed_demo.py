import json
import os
import random
import sqlite3
import uuid
from datetime import datetime, timedelta, timezone

from main import (
    compute_playing_handicap,
    init_db,
    stableford_points,
    strokes_received_for_hole,
)

DB_PATH = os.getenv("DB_PATH", "/app/data/golf.db")

CLUB_DISTANCES = {
    "Dr": (215, 240),
    "3W": (195, 215),
    "5W": (180, 198),
    "5i": (162, 176),
    "6i": (150, 164),
    "7i": (138, 152),
    "8i": (126, 140),
    "9i": (114, 128),
    "PW": (100, 115),
    "52°": (82, 98),
    "54°": (68, 84),
    "56°": (52, 68),
    "60°": (35, 52),
}


def seed_demo_rounds(reset_first: bool = False):
    init_db()
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL;")
    conn.execute("PRAGMA foreign_keys=ON;")

    if reset_first:
        with conn:
            conn.executescript(
                "DELETE FROM hole_stats; DELETE FROM shots; DELETE FROM rounds; DELETE FROM sqlite_sequence;"
            )

    hcp_row = conn.execute("SELECT value FROM settings WHERE key = 'exact_hcp'").fetchone()
    exact_hcp = float(hcp_row["value"]) if hcp_row else 22.0

    courses = conn.execute("SELECT * FROM courses ORDER BY id ASC").fetchall()
    if not courses:
        conn.close()
        return

    random.seed(42)
    now = datetime.now(timezone.utc)

    demo_configs = [
        (courses[0], 14, "closed", 18),
        (courses[min(1, len(courses) - 1)], 7, "closed", 18),
        (courses[min(2, len(courses) - 1)], 1, "active", 9),
    ]

    with conn:
        for course, days_ago, status, holes_to_play in demo_configs:
            pars = json.loads(course["pars_json"])
            sis = json.loads(course["si_json"])
            par_total = sum(pars)
            playing_hcp = compute_playing_handicap(
                exact_hcp, course["slope"], course["course_rating"], par_total
            )

            r_date = (now - timedelta(days=days_ago)).strftime("%Y-%m-%d")
            created_ts = (now - timedelta(days=days_ago)).isoformat()
            closed_ts = (now - timedelta(days=days_ago, hours=-4)).isoformat() if status == "closed" else None

            cur = conn.execute(
                """INSERT INTO rounds
                   (course_id, course_name, tee_name, exact_hcp, slope, course_rating, playing_hcp, pars_json, distances_json, si_json, round_date, status, closed_at, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    course["id"],
                    f"{course['name']} (Demo)",
                    course["tee_name"],
                    exact_hcp,
                    course["slope"],
                    course["course_rating"],
                    playing_hcp,
                    course["pars_json"],
                    course["distances_json"],
                    course["si_json"],
                    r_date,
                    status,
                    closed_ts,
                    created_ts,
                ),
            )
            round_id = cur.lastrowid

            for hole in range(1, holes_to_play + 1):
                par = pars[hole - 1]
                si = sis[hole - 1]
                strokes_rec = strokes_received_for_hole(playing_hcp, si)
                shot_num = 1
                approaches = 0
                hole_penalties = 0
                hole_fw = None

                if par == 3:
                    tee_club = random.choice(["8i", "7i", "6i", "9i"])
                    d_min, d_max = CLUB_DISTANCES[tee_club]
                    qual = random.choices(["good", "miss"], weights=[0.65, 0.35])[0]
                    dist = random.randint(d_min, d_max) if qual == "good" else None
                    pen = 1 if (qual == "miss" and random.random() < 0.2) else 0
                    hole_penalties += pen
                    conn.execute(
                        """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                           VALUES (?, ?, ?, ?, ?, ?, 'watch', ?, NULL, ?, ?)""",
                        (str(uuid.uuid4()), round_id, hole, shot_num, tee_club, dist, qual, pen, created_ts),
                    )
                    shot_num += 1
                    hit_gir = (qual == "good" and pen == 0)
                    if not hit_gir:
                        app_club = random.choice(["54°", "56°", "60°"])
                        conn.execute(
                            """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                               VALUES (?, ?, ?, ?, ?, ?, 'watch', 'good', NULL, 0, ?)""",
                            (str(uuid.uuid4()), round_id, hole, shot_num, app_club, random.randint(15, 38), created_ts),
                        )
                        shot_num += 1
                        approaches = 1

                elif par == 4:
                    tee_club = random.choices(["Dr", "3W", "5W"], weights=[0.7, 0.15, 0.15])[0]
                    d_min, d_max = CLUB_DISTANCES[tee_club]
                    qual = random.choices(["good", "miss"], weights=[0.68, 0.32])[0]
                    dist = random.randint(d_min, d_max) if qual == "good" else None
                    fw = (1 if (qual == "good" and random.random() < 0.72) else 0) if tee_club == "Dr" else None
                    hole_fw = fw
                    pen = 1 if (qual == "miss" and random.random() < 0.25) else 0
                    hole_penalties += pen
                    conn.execute(
                        """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                           VALUES (?, ?, ?, ?, ?, ?, 'watch', ?, ?, ?, ?)""",
                        (str(uuid.uuid4()), round_id, hole, shot_num, tee_club, dist, qual, fw, pen, created_ts),
                    )
                    shot_num += 1

                    iron_club = random.choice(["6i", "7i", "8i", "9i", "PW", "52°"])
                    i_min, i_max = CLUB_DISTANCES[iron_club]
                    i_qual = random.choices(["good", "miss"], weights=[0.62, 0.38])[0]
                    i_dist = random.randint(i_min, i_max) if i_qual == "good" else None
                    conn.execute(
                        """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                           VALUES (?, ?, ?, ?, ?, ?, 'watch', ?, NULL, 0, ?)""",
                        (str(uuid.uuid4()), round_id, hole, shot_num, iron_club, i_dist, i_qual, created_ts),
                    )
                    shot_num += 1

                    hit_gir = (qual == "good" and i_qual == "good" and pen == 0)
                    if not hit_gir:
                        app_club = random.choice(["52°", "56°", "60°"])
                        conn.execute(
                            """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                               VALUES (?, ?, ?, ?, ?, ?, 'watch', 'good', NULL, 0, ?)""",
                            (str(uuid.uuid4()), round_id, hole, shot_num, app_club, random.randint(12, 42), created_ts),
                        )
                        shot_num += 1
                        approaches = 1

                else:  # Par 5
                    tee_club = "Dr"
                    d_min, d_max = CLUB_DISTANCES[tee_club]
                    qual = random.choices(["good", "miss"], weights=[0.68, 0.32])[0]
                    dist = random.randint(d_min, d_max) if qual == "good" else None
                    fw = 1 if (qual == "good" and random.random() < 0.72) else 0
                    hole_fw = fw
                    pen = 1 if (qual == "miss" and random.random() < 0.25) else 0
                    hole_penalties += pen
                    conn.execute(
                        """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                           VALUES (?, ?, ?, ?, ?, ?, 'watch', ?, ?, ?, ?)""",
                        (str(uuid.uuid4()), round_id, hole, shot_num, tee_club, dist, qual, fw, pen, created_ts),
                    )
                    shot_num += 1

                    layup_club = random.choice(["5W", "5i", "6i"])
                    l_min, l_max = CLUB_DISTANCES[layup_club]
                    conn.execute(
                        """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                           VALUES (?, ?, ?, ?, ?, ?, 'watch', 'good', NULL, 0, ?)""",
                        (str(uuid.uuid4()), round_id, hole, shot_num, layup_club, random.randint(l_min, l_max), created_ts),
                    )
                    shot_num += 1

                    wedge_club = random.choice(["PW", "52°", "54°", "56°"])
                    w_min, w_max = CLUB_DISTANCES[wedge_club]
                    w_qual = random.choices(["good", "miss"], weights=[0.7, 0.3])[0]
                    w_dist = random.randint(w_min, w_max) if w_qual == "good" else None
                    conn.execute(
                        """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                           VALUES (?, ?, ?, ?, ?, ?, 'watch', ?, NULL, 0, ?)""",
                        (str(uuid.uuid4()), round_id, hole, shot_num, wedge_club, w_dist, w_qual, created_ts),
                    )
                    shot_num += 1

                    hit_gir = (w_qual == "good" and pen == 0)
                    if not hit_gir:
                        conn.execute(
                            """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                               VALUES (?, ?, ?, ?, '60°', ?, 'watch', 'good', NULL, 0, ?)""",
                            (str(uuid.uuid4()), round_id, hole, shot_num, random.randint(10, 30), created_ts),
                        )
                        shot_num += 1
                        approaches = 1

                putts = random.choices([1, 2, 3], weights=[0.22, 0.64, 0.14])[0]
                for _ in range(putts):
                    conn.execute(
                        """INSERT INTO shots (client_uuid, round_id, hole, shot_number, club, distance_m, source, quality, fairway_hit, penalty_strokes, created_at)
                           VALUES (?, ?, ?, ?, 'Putt', NULL, 'watch', 'good', NULL, 0, ?)""",
                        (str(uuid.uuid4()), round_id, hole, shot_num, created_ts),
                    )
                    shot_num += 1

                score = (shot_num - 1) + hole_penalties
                stb = stableford_points(score, par, strokes_rec)
                conn.execute(
                    """INSERT INTO hole_stats
                       (round_id, hole, par, stroke_index, strokes_received, gir, fairway_hit, putts, approaches, penalties, score, stableford_pts, updated_at)
                       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    (
                        round_id,
                        hole,
                        par,
                        si,
                        strokes_rec,
                        1 if hit_gir else 0,
                        hole_fw,
                        putts,
                        approaches,
                        hole_penalties,
                        score,
                        stb,
                        created_ts,
                    ),
                )

    conn.close()
    print(f"✅ Datos de demostración generados (3 rondas con HCP exacto {exact_hcp}).")


if __name__ == "__main__":
    import sys
    reset = "--clean" in sys.argv
    seed_demo_rounds(reset_first=reset)
