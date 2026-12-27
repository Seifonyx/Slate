"""Makes Engine/Resources/emoji.txt: the emoji in their groups, with the words to find them by.

  python -X utf8 tools/build_emoji.py

A line: emoji, tab, words to search by, tab, words that bring it up while typing. "# Name" starts a group.
The names come from Python's own Unicode tables. The words, English and Franko, were written for this keyboard.
"""
import os, sys, unicodedata

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GROUPS = {
    "Faces": "😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 🫠 😉 😊 😇 🥰 😍 🤩 😘 😗 ☺️ 😚 😙 🥲 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🫢 🫣 🤫 🤔 🫡 🤐 🤨 😐 😑 😶 🫥 😏 😒 🙄 😬 🤥 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 🤯 🤠 🥳 🥸 😎 🤓 🧐 😕 🫤 😟 🙁 ☹️ 😮 😯 😲 😳 🥺 🥹 😦 😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 ☠️ 💩 🤡 👹 👺 👻 👽 👾 🤖 😺 😸 😹 😻 😼 😽 🙀 😿 😾 🙈 🙉 🙊",
    "Hearts": "❤️ 🩷 🧡 💛 💚 💙 🩵 💜 🖤 🩶 🤍 🤎 💔 ❤️‍🔥 ❤️‍🩹 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 💌 💋 💯 💢 💥 💫 💦 💨 💬 💭 💤 ✨ ⭐ 🌟 🔥 🎉 🎊",
    "People": "👋 🤚 🖐️ ✋ 🖖 🫱 🫲 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 👆 🖕 👇 ☝️ 🫵 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦾 👂 👃 🧠 🦷 👀 👁️ 👅 👄 🫦 👶 🧒 👦 👧 🧑 👨 👩 🧔 👴 👵 🙍 🙎 🙅 🙆 💁 🙋 🧏 🙇 🤦 🤦‍♂️ 🤦‍♀️ 🤷 🤷‍♂️ 🤷‍♀️ 👮 🕵️ 💂 👷 🤴 👸 👳 🧕 🤵 👰 🤰 👼 🎅 🦸 🦹 🧙 🧚 🧛 🧜 🧞 🧟 💆 💇 🚶 🧍 🏃 💃 🕺 👯 🧖 🧘 🛀 🛌 👭 👫 👬 💏 💑 👨‍👩‍👦 👨‍👩‍👧 👨‍👩‍👧‍👦 👨‍💻 👩‍💻 👨‍⚕️ 👩‍⚕️ 👨‍🎓 👩‍🎓 👨‍🍳 👩‍🍳 👨‍🏫 👩‍🏫 👣",
    "Animals": "🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐻‍❄️ 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🐒 🐔 🐧 🐦 🐤 🐣 🦆 🦅 🦉 🦇 🐺 🐗 🐴 🦄 🐝 🐛 🦋 🐌 🐞 🐜 🦟 🕷️ 🦂 🐢 🐍 🦎 🐙 🦑 🦐 🦀 🐡 🐠 🐟 🐬 🐳 🐋 🦈 🐊 🐅 🐆 🦓 🦍 🐘 🦛 🐪 🐫 🦒 🐃 🐄 🐎 🐖 🐑 🐐 🦌 🐕 🐩 🐈 🐓 🦚 🦜 🦢 🐇 🦝 🦥 🐁 🐀 🐿️ 🦔 🐾 🌵 🎄 🌲 🌳 🌴 🌱 🌿 ☘️ 🍀 🍃 🍂 🍁 🍄 💐 🌷 🌹 🥀 🌺 🌸 🌼 🌻 🌞 🌝 🌚 🌙 🌍 🪐 ☀️ 🌤️ ⛅ ☁️ 🌧️ ⛈️ 🌩️ ❄️ ⛄ 🌬️ 🌪️ 🌈 ☔ ⚡ 🌊",
    "Food": "🍏 🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🫐 🍈 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🍆 🥑 🥦 🥬 🥒 🌶️ 🌽 🥕 🧄 🧅 🥔 🍠 🥐 🍞 🥖 🥨 🧀 🥚 🍳 🧈 🥞 🧇 🥓 🥩 🍗 🍖 🌭 🍔 🍟 🍕 🥪 🥙 🧆 🌮 🌯 🥗 🥘 🍝 🍜 🍲 🍛 🍣 🍱 🥟 🍤 🍙 🍚 🍢 🍧 🍨 🍦 🥧 🧁 🍰 🎂 🍮 🍭 🍬 🍫 🍿 🍩 🍪 🌰 🥜 🍯 🥛 🍼 ☕ 🍵 🧃 🥤 🧋 🍺 🍻 🥂 🍷 🍹 🧊 🥄 🍴 🍽️",
    "Activity": "⚽ 🏀 🏈 ⚾ 🎾 🏐 🏉 🎱 🏓 🏸 🏒 🥅 ⛳ 🏹 🎣 🥊 🥋 🎽 🛹 ⛸️ 🎿 🏂 🏋️ 🤸 ⛹️ 🤾 🏌️ 🏇 🏄 🏊 🚣 🧗 🚴 🏆 🥇 🥈 🥉 🏅 🎖️ 🎗️ 🎫 🎪 🎭 🎨 🎬 🎤 🎧 🎼 🎹 🥁 🎷 🎺 🎸 🎻 🎲 ♟️ 🎯 🎳 🎮 🎰 🧩 🎁 🎈 🎀 🎆 🎇 🧨 🪔 🕌 🕋 ⛪ 📿 🌠",
    "Travel": "🚗 🚕 🚙 🚌 🏎️ 🚓 🚑 🚒 🚐 🛻 🚚 🚛 🚜 🛴 🚲 🛵 🏍️ 🚨 🚘 🚆 🚇 🚊 🚄 ✈️ 🛫 🛬 💺 🚀 🛸 🚁 ⛵ 🚤 🛳️ 🚢 ⚓ ⛽ 🚧 🚦 🚏 🗺️ 🗿 🗽 🗼 🏰 🏟️ 🎡 🎢 🎠 ⛲ ⛱️ 🏖️ 🏝️ 🏜️ 🌋 ⛰️ 🏕️ ⛺ 🏠 🏡 🏢 🏥 🏦 🏨 🏪 🏫 🏭 💒 🌅 🌄 🌇 🌆 🌃 🌉 🌌",
    "Objects": "⌚ 📱 💻 ⌨️ 🖥️ 🖨️ 🖱️ 💾 💿 📷 📸 📹 🎥 📞 ☎️ 📺 📻 🎙️ ⏰ ⏳ ⌛ 🔋 🪫 🔌 💡 🔦 🕯️ 💸 💵 💶 💰 💳 💎 ⚖️ 🔧 🔨 🛠️ 🪛 🔩 ⚙️ 🧲 🔫 💣 🔪 🛡️ 🚬 🔮 💈 🔭 🔬 🩹 🩺 💊 💉 🧬 🦠 🌡️ 🧹 🧺 🧻 🚽 🚿 🛁 🧼 🪥 🔑 🗝️ 🚪 🪑 🛋️ 🛏️ 🧸 🖼️ 🛍️ 🛒 🎓 👑 👒 🎩 🧢 👓 🕶️ 👔 👕 👖 🧣 🧤 🧥 🧦 👗 👙 👚 👛 👜 👝 🎒 👞 👟 👠 👡 👢 💍 💄 ☂️ ✉️ 📩 📧 📦 📜 📄 📊 📈 📉 📅 🗓️ 📋 📁 📂 📰 📓 📚 📖 🔖 🔗 📎 📐 📏 📌 📍 ✂️ 🖊️ ✏️ 📝 🔍 🔎 🔒 🔓",
    "Signs": "✅ ☑️ ✔️ ❌ ❎ ❗ ❓ ❕ ❔ ‼️ ⁉️ ⚠️ 🚫 ⛔ 🔞 📵 🔇 🔊 🔔 🔕 📢 📣 🆗 🆒 🆕 🆓 🆘 🔝 🔙 🔜 ➕ ➖ ➗ ✖️ ♾️ 💲 ™️ ©️ ®️ 🔴 🟠 🟡 🟢 🔵 🟣 ⚫ ⚪ 🟥 🟧 🟨 🟩 🟦 🟪 ⬛ ⬜ ▶️ ⏸️ ⏹️ ⏭️ ⏮️ 🔀 🔁 🔄 ⬆️ ➡️ ⬇️ ⬅️ ↗️ ↘️ ↩️ ☪️ ✝️ ☮️ ♻️ 0️⃣ 1️⃣ 2️⃣ 3️⃣ 4️⃣ 5️⃣ 6️⃣ 7️⃣ 8️⃣ 9️⃣ 🔟 #️⃣ 🏁 🚩 🏳️ 🏴",
}
FLAGS = """EG egypt masr|PS palestine falasteen|SA saudi arabia|AE emirates uae dubai|KW kuwait|QA qatar|BH bahrain|OM oman|JO jordan|LB lebanon|SY syria|IQ iraq|YE yemen|LY libya
SD sudan|TN tunisia|DZ algeria|MA morocco|TR turkey|US usa america|GB uk britain england|CA canada|AU australia|DE germany|FR france|ES spain|IT italy|NL netherlands holland|BE belgium|CH switzerland
AT austria|SE sweden|NO norway|DK denmark|FI finland|IE ireland|PT portugal|GR greece|PL poland|RU russia|UA ukraine|CN china|JP japan|KR korea|IN india|PK pakistan|ID indonesia|MY malaysia|TH thailand
BR brazil|AR argentina|MX mexico|CL chile|CO colombia|UY uruguay|HR croatia|RS serbia|NG nigeria|GH ghana|SN senegal|CM cameroon|ZA south africa|KE kenya|ET ethiopia|NZ new zealand"""
# emoji: words that bring it up | more words to find it by
WORDS = """
❤️ love lovee heart ba7bk ba7ebak ba7ebek b7bk bahebak bahebek ba7ebko ba7ebokom b7ebak bey7ebek ba7eb b7eb | red 7ob hob
😍 7elw helw 7elwa helwa gameel gamel gameela gamela gorgeous beautiful | in love eyes
😂 haha hahaha hahahaha hahahahaha lol lmao hehe hehehe funny da7k | laugh cry tears joy bade7ak
🤣 lmfao rofl hahahahahaha | rolling floor laugh
😭 crying cry sobbing | sad tears ba3ayat
😢 sad za3lan za3lana zaalan 7azeen hazeen | tear
😊 happy smile mabsoot mabsout mabsota farhan far7an far7ana | blush
😘 kiss bosa boosa bosat mwah | love
🥰 cute adorable | love hearts
😎 cool gamed gamda | sunglasses
😡 angry mad metday2 metdaye2 metnarfez | red 3asaby
😴 sleep sleepy tired nayem nayma hanam ta3ban taaban ta3bana goodnight | zzz nom
🥱 bored zah2an zahan zah2ana | yawn
🤔 think thinking hmm hmmm | wonder
🙄 whatever ya3ny | roll eyes
😱 omg scared 5ayef khayef | scream shock
😮 wow | surprised
😅 oops phew | sweat nervous
😳 awkward maksoof maksofa | blush shy
🥺 please pls plz | beg pleading
🤯 mind | blown shocked
🤢 disgusting eww ew 2araf araf | sick
🤒 sick 3ayan 3ayana | fever ill
🤕 hurt | injured headache sod3
🤫 secret | quiet shh
🤦 seriously | facepalm
🤷 idk dunno | shrug
🙏 thanks thank thx shokran shukran ameen amen inshallah insha2allah inshaallah yarab rabena 7amdulillah hamdulillah el7amdulillah alhamdulillah | pray please doaa
👍 okay ok tamam tmam mashy mashi | thumbs up yes good like
👎 bad we7esh wehesh | thumbs down no dislike
👌 perfect 3azama mazboot mazbout | ok fine
👏 bravo congratulations congrats | clap
💪 strong gym workout | muscle power
👋 hi hello hey bye salam | wave
🤝 deal ettafa2na | handshake agree
✌️ peace | victory
🤞 luck | fingers crossed
🔥 fire lit nar | hot
🎉 mabrook mabrouk mabrok party celebrate 3o2bal 3o2balak | tada congratulations
🎂 birthday hbd | cake 3eed milad
🎁 gift hedeya | present
🎈 | balloon party
✨ | sparkles shine
💯 hundred 100 meya | perfect score
💔 heartbroken | broken heart
🌙 ramadan | moon eid
🕌 mosque masged gam3 | pray islam
🎄 christmas | tree
☀️ sunny shams | sun
🌧️ rain rainy matar matara | cloud
❄️ cold bard bardan bardana | snow
🥵 hot 7arr 7ar 7arran | heat sweat
🥶 freezing sa23a | cold
☕ coffee cafe 2ahwa ahwa | hot
🍵 tea shay shai | green
🍕 pizza | food
🍔 burger | food
🍟 fries batates | potato
🍗 chicken fera5 ferakh | leg
🧆 falafel ta3meya | food
🥙 shawerma shawarma | sandwich
🍽️ dinner lunch 3asha ghada 8ada fetar ftar iftar hungry ga3an ga3ana gaan | food plate akl
🍳 breakfast eggs | cooking beed
⚽ football match matsh kora koora goal | soccer ball
🏆 champion | trophy win
🎮 game games gaming | play
🎵 song music mazzika mazika oghneya | note
🎧 headphones | music listen
🎬 movie film cinema | clapper
📚 study studying exam exams bazaker mozakra em7an emt7an emte7an | books
🎓 graduation college kolya koleya gam3a | cap university
💻 laptop computer code coding | work
📱 phone mobile telephone telephon | iphone
📸 photo picture sora soora selfie | camera
💰 money felos feloos floos flos | bag cash
💸 broke expensive 8aly ghaly | money fly
🚗 car 3arabeya 3arabya 3rbya | drive
✈️ travel flight airport safar mesafer msafer | plane
🏖️ beach sa7el sahel ba7r | sea sand
🏠 home house beet beit elbeet elbeit | building
⏰ alarm late mt25r met2a5ar | clock time
📍 location address | pin map
✅ done 5alas khalas 5las | check yes
❌ no la2 cancel | cross wrong
⚠️ warning careful 5aly | attention
🐶 dog kalb | puppy
🐱 cat 2otta otta | kitten
🌹 rose ward warda flowers | flower
💐 flower | bouquet
💍 wedding gawaz engaged 5otooba khotoba | ring marry fara7
👑 king queen malek maleka | crown
👀 look shoof shof | eyes see
💤 | sleep zzz
🏃 yalla yala run running coming gy | hurry
🫶 | heart hands love
🫡 | salute yes sir 7ader hader
💀 dead dying | skull
🤡 clown | joke
🤗 hug hugs 7odn hodn | embrace
🥳 yay hooray | party celebrate
😋 yummy delicious tasty | food la zeez
😏 | smirk
😬 | grimace awkward
🙈 shy | monkey
"""


def name(e):
    out = []
    for c in e:
        if c in "\ufe0f\u200d\u20e3":
            continue
        out.append(unicodedata.name(c, "").lower().replace("-", " "))
    return " ".join(out)


def main():
    seen, extra = set(), {}
    for l in WORDS.strip().splitlines():
        e, rest = l.split(" ", 1)
        a, _, b = rest.partition("|")
        extra[e] = (a.split(), b.split())
    rows, used = [], {}
    listed = {e for g in GROUPS.values() for e in g.split()}
    if set(extra) - listed - {"🎵"}:
        sys.exit("words for emoji that are in no group: " + " ".join(set(extra) - listed))
    for g, es in GROUPS.items():
        rows.append("# " + g)
        for e in (es + (" 🎵 🎶" if g == "Activity" else "")).split():
            if e in seen:
                sys.exit("twice: " + e)
            seen.add(e)
            say, find = extra.get(e, ([], []))
            for w in say:
                if w in used:
                    sys.exit(f"{w} brings up {used[w]} and {e}")
                used[w] = e
            rows.append(f"{e}\t{' '.join(dict.fromkeys(name(e).split() + find))}\t{' '.join(say)}")
    rows.append("# Flags")
    for f in FLAGS.replace("\n", "|").split("|"):
        code, words = f.split(" ", 1)
        rows.append("".join(chr(0x1F1E6 + ord(c) - 65) for c in code) + f"\tflag {words}\t")
    with open(os.path.join(HERE, "Engine/Resources/emoji.txt"), "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(rows) + "\n")
    print(sum(r[0] != "#" or r[1] != " " for r in rows), "emoji,", len(used), "words bring one up")


if __name__ == "__main__":
    main()
