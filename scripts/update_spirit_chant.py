import json
import sqlite3

path = r"assets/data/worship_songs.db"
conn = sqlite3.connect(path)
cur = conn.cursor()

new_sections = [
    {
        "name": "Intro",
        "lines": [
            "God is here",
            "Eh yaya, eh yaya, eh yaya",
            "Eh yaya, eh yaya, eh yaya",
            "Yah yah eh, eh yaya, eh yaya, eh yaya",
        ],
    },
    {
        "name": "Verse 1",
        "lines": [
            "We singing now and standing",
            "And we singing in the spirit",
            "It is the sound of battle",
            "It is the sound of battle",
        ],
    },
    {
        "name": "Chorus",
        "lines": [
            "Wherever You are, pray in the Holy Ghost",
            "Dance in the Holy Ghost, war in the Holy Ghost",
            "Wherever You are, pray in the Holy Ghost",
            "Dance in the Holy Ghost, sing in the Holy Ghost",
            "If You know Jesus, lift Your voice and sing in the Holy Ghost",
            "Blast in the Holy Ghost, pray in the Holy Ghost",
            "This is how we win, this is how we fight, this is how we win",
        ],
    },
    {
        "name": "Outro",
        "lines": [
            "You are here, Holy Ghost, we know You are here",
            "Holy Ghost, we know You are here",
            "Holy Ghost, we know You are here",
            "We know You are here",
        ],
    },
]

payload = json.dumps(new_sections, ensure_ascii=False)

for table in ("songs", "custom_songs"):
    cur.execute(
        f"UPDATE {table} SET sections_json = ? WHERE id = ? OR title LIKE ? OR artist LIKE ?",
        (
            payload,
            "spirit-chant-victoria-orenze",
            "%Spirit Chant%",
            "%Victoria Orenze%",
        ),
    )

conn.commit()

print("Updated rows:")
for table in ("songs", "custom_songs"):
    row = cur.execute(
        f"SELECT id, title, artist, sections_json FROM {table} WHERE id = ? OR title LIKE ? ORDER BY title LIMIT 1",
        ("spirit-chant-victoria-orenze", "%Spirit Chant%"),
    ).fetchone()
    print(table, row[0], row[1], row[2])
    print(row[3][:500])

conn.close()
