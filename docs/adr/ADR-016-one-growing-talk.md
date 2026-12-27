# ADR-016: a talk is one prompt that only grows (2026-12-27)

**Status:** built (1.11.1-alpha). **Context:** developer: "improve AI performance by a lot", "improve the talking... make it have more options and mechanics". Every line cost two or three requests, each read hundreds of old words again, and most of the model ran on the processor.

**Decision**
1. One append-only prompt per conversation (`src/sim/talk_thread.gd`). The model (a hybrid) can only go on from where it stopped, so nothing before the end is ever changed; what happened is told as a note with the player's next line.
2. Each answer starts with a label. A grammar allows only the labels this person has; the GAME decides and does; then the same prompt goes on with the words.
3. Plain lines (a yes in a bargain, "any work?") are read by rules (`Bargain`), without the AI. A rule may also overrule the model where its label can't be (`could_be`).
4. The part that is the same for everybody is kept on disk. Layers on the graphics card follow what Windows says is really free.
5. A new thing to get done by talking = an entry in `talk_acts.gd`: always true facts, always something you can see happen.

**Options not taken:** a smaller model (0.8B: too weak, removed 2026-12-05); several slots per person (memory); letting the model call functions with free arguments (it invents sums and names).

**Consequences:** first words 3.0 -> 0.4 s, whole answers 6.3 -> 0.8 s (docs/ai_benchmark_2026-12-13.md). A long talk is reread once it is over 3,750 tokens (about 3 s). Worked examples are contagious: what stands in them is said by everybody, so keep them bland.
