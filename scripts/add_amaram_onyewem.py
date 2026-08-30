import sys
import os

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import song_db_manager

song = {
    "id": "amaram-onye-nwem-mercy-chinwo-jerry-eze",
    "title": "Amaram Onye Nwem (I Know Who Owns Me)",
    "artist": "Mercy Chinwo ft. Pastor Jerry Eze",
    "key": "G",
    "category": "Worship",
    "phonetics": "amaram onye nwem amaram onyewem i know who owns me mercy chinwo pastor jerry eze nsppd he is a god who never forgets his own never seen the righteous forsaken seeds beg bread promises yea amen never sleeps never slumbers daniel lion den widows son",
    "sections": [
        {
            "name": "Chorus",
            "lines": [
                "Amaram Onye nwem (I know who owns me)",
                "Amaram Onye nwem (I know who owns me)",
                "He's a God who never forgets His own o",
                "Amaram Onye nwem!"
            ]
        },
        {
            "name": "Verse 1 (Mercy Chinwo)",
            "lines": [
                "I've never seen the righteous forsaken",
                "Or His seeds beg for bread oh",
                "He's a God who never forgets His own",
                "Amaram Onye nwem!"
            ]
        },
        {
            "name": "Verse 2",
            "lines": [
                "What He says will surely come to pass",
                "All His promises are Yea and Amen",
                "He never sleeps, He never slumbers",
                "Amaram Onye nwem!"
            ]
        },
        {
            "name": "Bridge (Pastor Jerry Eze)",
            "lines": [
                "He preserved Daniel in the lion's den",
                "He brought life to the widow's son",
                "Ever-present help in the time of trouble",
                "Amaram Onye nwem!"
            ]
        },
        {
            "name": "Outro",
            "lines": [
                "Amaram Onye nwem, Amaram Onye nwem",
                "He's a God who never forgets His own!"
            ]
        }
    ]
}

if __name__ == '__main__':
    print("Syncing Amaram Onye Nwem...")
    song_db_manager.sync_song(song)
    print("\nVerifying search matches:")
    song_db_manager.search_songs("amaram onye nwem")
    song_db_manager.search_songs("amaram onyewem")
    song_db_manager.search_songs("pastor jerry eze")
