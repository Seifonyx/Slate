# Slate

A keyboard for the iPhone, for people who write English and Franko (Egyptian Arabic in Latin letters) in the same message.

- Numbers above the letters, because in Franko they are letters.
- An autocorrect that fixes English typos and never touches Franko. It never turns a word into Arabic.
- Swipe typing in both languages, and a swipe on delete that takes words away and brings them back.
- Emoji: suggested while typing, and found by English and Franko words.
- A clipboard: what you copy waits in a list, and the important things can be pinned.
- What you type and copy stays on the phone. There is no network code in it, and every build is checked for that.

It is installed as part of [Tandem](https://github.com/Seifonyx/Tandem).

## Word lists

`Engine/Resources/words.bin` is made from these, changed and mixed together:

- English sentences from [Tatoeba](https://tatoeba.org), [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/): which words follow each other.
- [FrequencyWords](https://github.com/hermitdave/FrequencyWords) by Hermit Dave, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), from OpenSubtitles: how common words are. `words.bin` is therefore under CC BY-SA 4.0 too.
- [SCOWL](http://wordlist.aspell.net), copyright 2000-2018 by Kevin Atkinson: correct spellings. Its notice is in [data/SCOWL-Copyright.txt](data/SCOWL-Copyright.txt).
- The Franko list, `data/franko.txt`, was written for this keyboard.
