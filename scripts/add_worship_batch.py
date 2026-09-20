import sys
import os

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import song_db_manager

SONGS = [
    {
        "id": "reign-jesus-reign-joe-mettle",
        "title": "Reign Jesus Reign (King of Zion)",
        "artist": "Joe Mettle",
        "key": "G",
        "category": "Praise",
        "phonetics": "reign jesus reign king of zion judah's lion who is like unto thee oh lord among the gods glorious in holiness fearful in wonders true in wonders great i am who can compare with you joe mettle",
        "sections": [
            {
                "name": "Chorus",
                "lines": [
                    "Reign Jesus reign",
                    "Reign Jesus reign",
                    "King of Zion",
                    "Judah's Lion",
                    "Reign Jesus reign"
                ]
            },
            {
                "name": "Verse 1",
                "lines": [
                    "Who is like unto Thee, O Lord?",
                    "Who is like unto Thee, O Lord?",
                    "Who is like unto Thee, O Lord?",
                    "Who is like unto Thee, O Lord?"
                ]
            },
            {
                "name": "Verse 2",
                "lines": [
                    "Among the gods",
                    "Among the gods",
                    "Who is like Thee",
                    "Glorious in holiness",
                    "Fearful in praises, doing wonders"
                ]
            },
            {
                "name": "Verse 3",
                "lines": [
                    "Who is there like You, O God?",
                    "You were created as Father in Your likeness",
                    "Who is there like You, O God?",
                    "It's an honour to stand and worship You"
                ]
            },
            {
                "name": "Chorus 2",
                "lines": [
                    "We lift our hands",
                    "To the great I Am",
                    "Who can compare with You?",
                    "We lift our hands",
                    "To the great I Am",
                    "Who can compare with You?"
                ]
            }
        ]
    },
    {
        "id": "eze-dare-david",
        "title": "Eze",
        "artist": "Dare David ft. Osby Berry",
        "key": "C",
        "category": "Praise",
        "phonetics": "eze king eze dare david osby berry you alone deserve the praise your name is highly lifted up above every other name miracle working god all power belongs to you mighty god great i am jesus we give you all the praise everlasting osby",
        "sections": [
            {
                "name": "Verse 1",
                "lines": [
                    "Your name is highly lifted up",
                    "Above every other name, we say",
                    "You alone deserve the praise",
                    "You are the miracle-working God",
                    "All power belongs to You, we say",
                    "You alone deserve the praise",
                    "You are the same yesterday",
                    "Today and forevermore, we declare",
                    "You alone deserve the praise",
                    "You are the mighty God, the great I Am"
                ]
            },
            {
                "name": "Chorus",
                "lines": [
                    "Say Eze",
                    "Eze, Eze, Eze",
                    "You alone deserve the praise",
                    "Say Eze",
                    "Eze, Eze, Eze",
                    "You alone deserve the praise"
                ]
            },
            {
                "name": "Verse 2",
                "lines": [
                    "Your name is highly lifted up",
                    "Above every other name",
                    "You alone deserve the praise",
                    "You're the miracle-working God",
                    "All the power belongs to You, we say",
                    "You alone deserve the praise",
                    "God, You are the same yesterday",
                    "And today and forevermore, we say",
                    "You alone deserve the praise",
                    "My God, You are a mighty God",
                    "And You're the great I Am"
                ]
            },
            {
                "name": "Chorus 2",
                "lines": [
                    "Say Jesus",
                    "Jesus, Jesus, Jesus",
                    "You alone deserve the praise",
                    "Say Jesus",
                    "Jesus, Jesus, Jesus",
                    "You alone deserve the praise"
                ]
            },
            {
                "name": "Verse 3",
                "lines": [
                    "You're an excellent Father, there is none like You",
                    "We searched the world, we searched the world",
                    "And until they found no one like You",
                    "That's why You alone deserve it",
                    "You deserve my praise, You deserve my praise, You deserve it"
                ]
            },
            {
                "name": "Bridge",
                "lines": [
                    "We give You all the praise",
                    "We give You all the praise",
                    "We give You all, Eze",
                    "We give You all the praise",
                    "We give You all the praise",
                    "We give You all, Eze"
                ]
            },
            {
                "name": "Bridge 2",
                "lines": [
                    "I will praise You",
                    "From everlasting",
                    "Everlasting to everlasting",
                    "Lord, I will praise You",
                    "I will serve You",
                    "From everlasting",
                    "Everlasting to everlasting",
                    "Lord, I will worship You",
                    "I will love You",
                    "From everlasting",
                    "Everlasting to everlasting",
                    "Lord, I will praise You"
                ]
            },
            {
                "name": "Outro",
                "lines": [
                    "Say Eze",
                    "Eze, Eze, Eze",
                    "You alone deserve the praise",
                    "Oh Lord, You're my Eze",
                    "Eze, Eze, Eze",
                    "You alone deserve the praise",
                    "We worship",
                    "We worship",
                    "Eze, Eze, Eze",
                    "You alone deserve the praise"
                ]
            }
        ]
    },
    {
        "id": "there-is-a-place-paul-enenche",
        "title": "There Is a Place",
        "artist": "Dr. Paul Enenche & The Dunamis Voices International",
        "key": "C",
        "category": "Worship",
        "phonetics": "there is a place my heart cries out for lord yearning deep calls to the dwelling secret place holy place see your face glory know you more power of your presence fragrance of your great love warmth of your embrace flame of your love wealth of your grace paul enenche dunamis voices international dvi",
        "sections": [
            {
                "name": "Verse 1",
                "lines": [
                    "There is a place my heart cries out for, Lord",
                    "There is a place I am yearning for",
                    "It is a place where deep calls to the deep",
                    "I am overwhelmed by this deep longing, Lord",
                    "There is a place my heart cries out for, Lord",
                    "There is a place I am yearning for",
                    "It is a place where deep calls to the deep",
                    "Oh, it is a place of Your dwelling, Lord"
                ]
            },
            {
                "name": "Chorus",
                "lines": [
                    "Take me, Lord, to Your secret place, Lord",
                    "Take me by the hand to Your holy place",
                    "Let me see Your face and Your glory, Lord",
                    "Let me know You more than I have known You, Lord"
                ]
            },
            {
                "name": "Verse 2",
                "lines": [
                    "For the glory of Your face, O Lord",
                    "For the power of Your presence, Lord",
                    "For the fragrance of Your great love",
                    "Oh, I am consumed by this passion, O Lord",
                    "For the glory of Your face, O Lord",
                    "For the power of Your presence, Lord",
                    "For the fragrance of Your great love",
                    "Oh, please let me dwell in Your presence, O Lord"
                ]
            },
            {
                "name": "Verse 3",
                "lines": [
                    "Lord, let me feel the warmth of Your embrace",
                    "Let me feel the flame of Your love",
                    "Oh, let me know the wealth of Your grace",
                    "Oh Lord, the desire of my heart is for You",
                    "Lord, let me feel the warmth of Your embrace",
                    "Let me feel the flame of Your love",
                    "Oh, let me know the wealth of Your grace",
                    "Oh, please let me dwell in Your presence, O Lord"
                ]
            }
        ]
    },
    {
        "id": "my-life-is-in-your-hands-kirk-franklin",
        "title": "My Life Is In Your Hands",
        "artist": "Kirk Franklin & Maverick City Music",
        "key": "F",
        "category": "Worship",
        "phonetics": "my life is in your hands kirk franklin maverick city music no matter what you're going through i know that i can make it i can stand don't have to worry don't be afraid joy comes in the morning troubles don't last always friend in jesus wipe your tears away heart is broken lift your hands tests and trials nowhere to be found with jesus i can take it",
        "sections": [
            {
                "name": "Intro",
                "lines": [
                    "No matter what you're going through",
                    "I know that you can stand",
                    "For your life is in His hands"
                ]
            },
            {
                "name": "Verse 1",
                "lines": [
                    "You don't have to worry and don't you be afraid",
                    "Joy comes in the morning, troubles they don't last always",
                    "For there's a friend in Jesus who will wipe your tears away",
                    "And if your heart is broken, just lift your hands and say"
                ]
            },
            {
                "name": "Chorus",
                "lines": [
                    "Oh, I know that I can make it",
                    "I know that I can stand",
                    "No matter what may come my way",
                    "My life is in your hands",
                    "With Jesus I can take it",
                    "With Him I know I can stand",
                    "No matter what may come my way",
                    "My life is in your hands"
                ]
            },
            {
                "name": "Verse 2",
                "lines": [
                    "So when the tests and trials may seem to get you down",
                    "And all your friends and loved ones are nowhere to be found",
                    "Remember, there's a friend in Jesus who will wipe your tears away",
                    "And if your heart is broken, just lift your hands and say"
                ]
            },
            {
                "name": "Outro",
                "lines": [
                    "Thank You Jesus, no matter what you're going through",
                    "His grace and mercy endures forever",
                    "He loves you, I know He does",
                    "Oh hallelujah, hallelujah, oh Lord",
                    "Thank You, Jesus"
                ]
            }
        ]
    },
    {
        "id": "capable-god-judikay",
        "title": "Capable God",
        "artist": "Judikay",
        "key": "G",
        "category": "Worship",
        "phonetics": "capable god judikay what can't you do what won't you do nothing impossible with our god you do not lie you do not fail what is hard for you to do it doesn't exist it can never ever exist according to your knowledge your will for me i just need to align not a man that changes your mind those that know you will trust in you not in horses and chariots by the arm of flesh no man can prevail my confidence is you ask abraham and sarah woman with the issue of blood mama hannah blind bartimaeus israelites",
        "sections": [
            {
                "name": "Intro",
                "lines": [
                    "Uh oh oh oh oh oh oh",
                    "Capable God o"
                ]
            },
            {
                "name": "Chorus",
                "lines": [
                    "What can't You do?",
                    "What won't You do?",
                    "Nothing impossible",
                    "Nothing impossible",
                    "What can't You do?",
                    "What won't You do?",
                    "Nothing impossible with our God"
                ]
            },
            {
                "name": "Chorus 2",
                "lines": [
                    "You do not lie",
                    "You do not fail",
                    "What is hard for You to do?",
                    "It doesn't exist oh",
                    "It can never ever exist oh"
                ]
            },
            {
                "name": "Verse 1",
                "lines": [
                    "According to Your knowledge and Your will for me",
                    "What You say You have done",
                    "I just need to align oh",
                    "Because You are not a man that changes Your mind oh",
                    "Those that know You will trust in You",
                    "Not in horses and chariots",
                    "By the arm of flesh",
                    "No man can prevail"
                ]
            },
            {
                "name": "Vamp",
                "lines": [
                    "No man, no man",
                    "No man, no man",
                    "My confidence is You",
                    "What is hard?",
                    "What is hard for You?",
                    "It can never exist oh"
                ]
            },
            {
                "name": "Verse 2",
                "lines": [
                    "Ask Abraham and Sarah",
                    "And the woman with the issue of blood oh",
                    "Nothing, nothing hard for You",
                    "Ask Mama Hannah oh",
                    "Blind Bartimaeus",
                    "Make You go ask the Israelites",
                    "Absolutely nothing hard for You"
                ]
            },
            {
                "name": "Outro",
                "lines": [
                    "No, no, no, no, no",
                    "Capable God oh oh",
                    "It can never ever exist oh"
                ]
            }
        ]
    },
    {
        "id": "have-you-seen-judikay",
        "title": "Have You Seen",
        "artist": "Judikay",
        "key": "C",
        "category": "Worship",
        "phonetics": "have you seen the lord fail lose judikay word of god never fails never falls truth always comes to pass be at rest with god all things are possible surely it has come to pass already done word of the king return void yea and amen when you say yes no man can say no you won't fail me nothing is hard for him take your glory jesus",
        "sections": [
            {
                "name": "Refrain",
                "lines": [
                    "Have you seen the Lord fail?",
                    "No",
                    "Have you seen the Lord fail?",
                    "No",
                    "Have you seen the Lord lose?",
                    "Have you seen the Lord fail?"
                ]
            },
            {
                "name": "Verse 1",
                "lines": [
                    "The word of God never fails",
                    "The word of God never falls",
                    "The word of God is the truth",
                    "It always comes to pass",
                    "Be at rest, for with God all things are possible",
                    "With God all things are possible"
                ]
            },
            {
                "name": "Vamp",
                "lines": [
                    "Surely, surely, surely",
                    "It has come to pass",
                    "Surely, surely, surely",
                    "It is already done"
                ]
            },
            {
                "name": "Verse 2",
                "lines": [
                    "Have you seen the word of the King return to Him void?",
                    "Have you seen the word of the King return to Him void?",
                    "Your word is yea and amen",
                    "It is the only say",
                    "When You say yes, no man can say no!"
                ]
            },
            {
                "name": "Bridge",
                "lines": [
                    "You won't fail me",
                    "No, no",
                    "You won't fail me",
                    "No, no",
                    "You don't know how to fail",
                    "Nothing is hard for Him",
                    "Nothing is hard for Jesus"
                ]
            },
            {
                "name": "Outro",
                "lines": [
                    "You won't fail me, Jesus",
                    "Take Your glory, Jesus",
                    "Take Your glory, Jesus",
                    "Yeah, yeah",
                    "Have you seen my Lord fail?",
                    "No, no, no, no",
                    "Have you seen my Lord lie?",
                    "Have you seen my Lord disappoint?"
                ]
            }
        ]
    }
]

if __name__ == '__main__':
    for song in SONGS:
        print(f"Syncing '{song['title']}' — {song['artist']}...")
        song_db_manager.sync_song(song)

    print("\nVerifying search matches:")
    for q in ["reign jesus reign", "king of zion", "eze dare david",
              "you alone deserve the praise", "there is a place",
              "secret place enenche", "my life is in your hands",
              "kirk franklin maverick city", "capable god judikay",
              "nothing impossible with our god", "have you seen the lord fail"]:
        song_db_manager.search_songs(q)
