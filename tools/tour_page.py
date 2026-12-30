import re, pathlib, html
wt=pathlib.Path("wt"); T=wt/"docs/tour_0.38.0"; old=(wt/"docs/tour_0.11.1/index.html").read_text(encoding="utf-8")
css=re.search(r"<style>.*?</style>",old,re.S).group(0).replace("</style>",".pages{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,440px),1fr));gap:22px;margin-top:28px}table{border-collapse:collapse;width:100%;margin-top:22px}td,th{text-align:left;padding:9px 14px 9px 0;border-top:1px solid #b07f3655;vertical-align:top}th{color:var(--gold);font-weight:500}td:first-child{color:var(--gold);white-space:nowrap}td:nth-child(2){white-space:nowrap;color:var(--dim)}</style>")
js=re.search(r"(<nav.*)</body>",old,re.S).group(1)
def film(n,cap,label): return f'<figure><video src="media/{n}.mp4" poster="media/{n}.jpg" muted loop playsinline controls preload="none" aria-label="{label}"></video><figcaption>{cap}</figcaption></figure>'
def pic(n,cap): return f'<figure><img src="media/{n}.jpg" alt="{html.escape(re.sub("<.*?>","",cap))}" loading="lazy"><figcaption>{cap}</figcaption></figure>'
stops=[]; k=[0]
def stop(title,short,n,cap,label,text,items,extra=""):
    k[0]+=1; i=k[0]; li="".join(f"<li>{x}</li>" for x in items)
    stops.append(f'<section class="band {["","wine","deep"][i%3]}" id="s{i}" data-stop="{i}. {short}"><div class="stop{" flip" if i%2==0 else ""}">{film(n,cap,label)}<div><p class="n">Stop {i}</p><h2>{title}</h2><p>{text}</p><ul>{li}</ul></div></div>{extra}</section>')
stop("Washed ashore","The first morning","town","The question was typed, and the answer made on the spot by an AI on the PC itself: the dock is \"about 270 metres west of here. For a coin I'd have carried you.\"","The player crosses a town square, asks a trader the way and runs on",
 "You start with nothing on a small island. A guide names one thing to do next: walk, talk, trade, fight a little, then sail. It ends once you reach a second island.",
 ["<b>T</b> talks to whoever you look at. Type anything: ask the way, haggle, beg, bet, threaten, hire.","People know what they saw or were told, nothing else. Word of you travels by ship.","The AI only speaks. What really happens is decided by the game's rules.","Everybody can be talked into something. There are six ways to argue, each once a day."])
stop("Work, trade and coins","Living from something","menus","The game menu: journal, bag, prices, combat, character, fame and system.","Clicking through every page of the game menu",
 "Every coin and every loaf comes from somewhere and goes somewhere. If a town runs out of grain, prices rise and people go hungry, and you can be the one who brings it.",
 ["Notice boards hold real jobs. Townspeople take them too, if you wait.","Traders sell what they really have, from the bench or the store. You can return things.","Cargo is bought cheap on one island and sold dear on another.","Your bag: use, hold, drop, pick up again, order your slots."],
 '<div class="pics">'+pic("board","A notice board and what hangs on it.")+pic("bench","At a trader's bench: the box tells what a thing is and does.")+pic("deal","Every deal shows what you give and what you get.")+'</div>')
stop("Up any wall","Climb and run","climb","A townsman goes up a house. Then the player climbs the same wall.","A player climbs the wooden wall of a house up to its roof",
 "Any wall, cliff or mast can be climbed. New: so can everybody else. Whoever is after you follows you onto the roof, and climbs down again.",
 ["Run at a wall and press <b>Space</b>. Low things are vaulted.","<b>New:</b> people lean into a hill, lift their knees, and sit back going down.","<b>New:</b> feet stay where they stand instead of sliding.","A blow makes a climber lose their hold."],
 '<div class="pics two">'+pic("climbing","New in 0.37: one of them on six different houses. The game works out every hold first.")+pic("holding","New in 0.36: everything is held its own way. Cutlass, pistol, pike, musket, axe, spade.")+'</div>')
stop("Steel and powder","Fighting","fight","Parry on gold, dodge on red.","A sword fight in a meadow with a parry",
 "Fights always have a reason, and most can be talked out of. If not: watch the lights. A gold flash can be parried, a red one only dodged.",
 ["<b>Q</b> parry or guard, <b>F</b> strike, <b>V</b> heavy blow, <b>Ctrl</b> dodge, <b>Tab</b> keep your eyes on one.","Dodge again to roll. Run and crouch to slide.","Swords, axes, pikes, pistols, muskets, and techniques you make yourself.","<b>C</b> sneaks: steal a purse, throw a stone, take somebody down from behind."])
stop("What is in your hands","Holding things","hold","Slot by slot: each thing has its own grip.","The player walks towards the camera while changing weapons",
 "Until 0.35 things lay on the back of the hand. Now they lie in the palm, the fingers close round them, and long guns are held with both hands.",
 ["Poles stand upright, axes rest on the shoulder, pistols point down.","The same rules hold for you and for everybody else.","Number keys or the mouse wheel change what you hold."])
stop("Your boat","Sailing","sail","Out from the dock, sail up, away.","The player runs down a dock, boards a boat and sails out",
 "Wind, current and waves are real forces here. A line on the screen tells you the one key to press while you learn.",
 ["<b>W</b> sails, <b>A</b> and <b>D</b> steer, <b>X</b> and <b>Z</b> set the sail.","<b>Shift</b> speeds up time: 3, 8, 25, 50, 75 times. From 25 up it stops by itself for land, storms and ships.","Eight kinds of ship, from a sailing boat to a man-of-war. Buy one, have one built, take one, or be given one."])
stop("Life aboard","Crew and boarding","deck","Leave the wheel, and she sails on while you walk the deck.","The player leaves the helm and walks about the deck",
 "Your crew are people you hired. They want wages, food and a post, and if things go badly they may take your ship.",
 ["<b>B</b> gives orders: tap for the sensible one, hold for the wheel, or type it in your own words.","Aim the cannons yourself, or order a broadside.","<b>New:</b> boarders swing over on ropes. Beaten pirates go back to their own ship.","Pirates, Marines and traders all sail for reasons of their own."],
 '<div class="pics two">'+pic("crew","The order wheel.")+pic("boarding","Boarding.")+'</div>')
stop("Weather with teeth","Storms","storm","A gale: rain, high seas, water over the rail.","A small boat in a storm at sea",
 "Clouds gather first, then the wind, then the rain. The sea grows with the wind and needs time to calm down again.",
 ["The waves you see are the waves that lift your boat.","Small boats struggle against a head sea. A harbour is a good idea.","Lightning first, then the thunder, later the farther away it is."])
stop("The shore","Water","shore","Into the surf and out for a swim.","The player runs across a beach into breaking waves and swims",
 "Waves slow down, stand up and break on the beach, run up the sand and drain back. Stand in it and it pulls at your legs.",
 ["Swim, dive with <b>Ctrl</b>, mind your breath and your strength.","Wrecks and treasure lie on the sea floor.","Rivers carry you along. Waterfalls push you under."])
stop("The chart","The map","map","From the whole sea down to a single street.","Zooming on the sea chart from the whole sea into a bay",
 "The chart shows what you have seen or heard of. The islands on it are the real ones, down to the houses.",
 ["Travel at once to any island or town you have set foot in.","Search, measure, plant flags, set a course.","Prices, food and mood of each place, as you last knew them."])
stop("Rain at night","Light and weather","night","Lit windows, wet streets, lanterns in the rain.","A walk through a rainy town at night",
 "Most people are home by now, and fewer eyes see you. The Marines keep their watch.",
 ["Lamps and windows are lit by those who live there.","Wet ground shines and mirrors what stands on it.","Beds, doors and habits: people really go home to sleep."])
stop("A shower in the afternoon","A town in the rain","wland","Sun, clouds, rain and sun again.","Rain comes and goes over the start town",
 "The same square in an hour of changing weather. People turn up their pace, and things dry slowly.",
 ["Fog in the morning, haze at noon, thunder in the evening.","Smoke leans with the same wind that fills your sails."])
stop("Snow","Another climate","wsnow","A town in the snow.","A walk through a snowy town with a fountain",
 "Thirteen kinds of land, and each builds, grows and dresses its own way: jungle, desert, highland, volcano, savanna, snow and more.",
 ["30 to 39 islands in a sea 200 km across, new in every world.","From a hamlet of a few huts to a city of hundreds of houses.","Each island has its own customs, feast days and old ruins."],
 '<div class="pics">'+pic("tropic","Thatched roofs in the tropics.")+pic("desert","A desert street.")+pic("volcano","Black stone on a volcano.")+'</div>')
V=(wt/"docs/VERSIONS.md").read_text(encoding="utf-8"); rows=[]
for l in V.splitlines():
    c=[x.strip() for x in l.strip().strip("|").split("|")]
    if len(c)>=4 and re.match(r"0\.\d+\.\d+$",c[0]): rows.append(c)
rows.sort(key=lambda c:[int(x) for x in c[0].split(".")],reverse=True)
table="".join(f"<tr><td>{c[0]}</td><td>{c[2]}</td><td>{html.escape(' | '.join(c[3:]))}</td></tr>" for c in rows)
pages=[("Tab_journal","Journal: your missions and your story."),("Tab_bag","Bag: what you carry, and what to do with it."),("Tab_prices","Prices: what you saw traders ask."),("Tab_combat","Combat: weapons, mastery and techniques."),("Tab_character","Character: looks, strengths, crew and flag."),("Tab_reputation","Fame: who the great ones are, and what is said of you."),("Tab_system","System: save, load, settings."),("settings","Settings: graphics from low to ultra.")]
ctl=eval(re.search(r'"CONTROLS_TEXT": (".*")',(wt/"data/text/en.json").read_text(encoding="utf-8")).group(1)); keys=""
ctl=ctl.replace("(3, 8, 25 times)","(3, 8, 25, 50, 75 times)")
for l in ctl.split("\n"):
    if " | " not in l: keys+=f"<h3 style='margin-top:30px'>{l}</h3>"; continue
    keys+="<dl>"+"".join("<div><dt>%s</dt><dd>%s</dd></div>"%tuple(html.escape(y) for y in (x.split(": ",1)+[""])[:2]) for x in l.split(" | "))+"</dl>"
ver=rows[0][0]
out=f'''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Dead Reckoning {ver} tour</title>
{css}</head><body>
<header class="hero" id="start" data-stop="Start"><video src="media/deck.mp4" poster="media/deck.jpg" muted loop playsinline preload="metadata" aria-label="A boat under sail on the open sea"></video>
<div><img class="orn" src="media/crest.png" alt=""><h1>Dead Reckoning</h1><p>The whole game so far, version {ver} alpha: how to play it, how it looks, every menu, and how it got here.</p>
<p style="font-size:17px;color:var(--dim)">All films are the game itself. A small program plays it with real keys and mouse, which you see at the bottom left. Some moments were set up for the film. Use the bar below or the arrow keys.</p></div></header>
<section class="band" id="what" data-stop="What it is"><h2>A pirate world where nothing comes from nothing</h2>
<p>An open sea in the age of sail. Be a trader, a pirate, a Marine, a thief, or a captain under your own flag. Every world is grown anew, and it goes on without you: crews sail, towns starve or prosper, people marry, fight and remember.</p>
<div class="nums"><div><b>1,000,000</b><span>people at most in one world</span></div><div><b>200 km</b><span>of sea, 30 to 39 islands</span></div><div><b>{len(rows)}</b><span>versions since 29 November</span></div><div><b>0</b><span>paid assets: free licences, or made for this game</span></div></div></section>
{"".join(stops)}
<section class="band" id="stories" data-stop="Stories"><h2>Stories nobody wrote for you</h2><p>A raid, a stolen ship, a killing: it really happened on that island, and somebody there really did it. A story grows out of it, scene after scene.</p>
<ul><li>Talk, search, follow somebody, break in, dive, free a captive, set a trap, chase somebody down.</li><li>Clues point to one of the suspects. You can accuse the wrong one, and the story goes on from there.</li><li>One scene leads to the next, and people you met come back. There are 28 ways it can end.</li></ul></section>
<section class="band wine" id="looks" data-stop="How it looks"><h2>How it looks now</h2><p>The complaint was "good textures, but it looks so flat". These versions answer it.</p>
<ul><li><b>Depth:</b> joints between paving stones, bricks, boards and roof tiles lie really further in, near you. Since 0.38 also sand, gravel, rock and bare earth.</li><li><b>Shade:</b> cracks and corners stay dark in sunlight too.</li><li><b>Air:</b> chimney smoke, petals, ash, butterflies by day, moths round the lamps.</li><li><b>Light:</b> sun, sky and lamps, with reflections on water, glass and wet streets.</li></ul>
<div class="pics two">{pic("ground","Square and rock: on the left with depth on paving only, on the right 0.38. The difference is small from this far, and clearer at your feet.")}{pic("hair","Hair of single strands, since 0.23.")}</div></section>
<section class="band deep" id="menus" data-stop="All menus"><h2>Every menu</h2><p>Carved gold and wine red damask, all drawn for this game. The letters are Crimson Pro, a free typeface.</p><div class="pages">{"".join(pic(a,b) for a,b in pages)}</div></section>
<section class="band" id="keys" data-stop="Keys"><h2>Keys</h2>{keys}</section>
<section class="band wine" id="speed" data-stop="Speed"><h2>How fast it runs</h2><p>Measured on 30 December on the PC it is made on (Radeon RX 5700 XT, 1920 x 1080, High preset, a million people).</p>
<div class="nums"><div><b>109</b><span>frames a second, walking in the start town</span></div><div><b>58 to 100</b><span>frames a second in the biggest town: it swings a lot from run to run</span></div></div></section>
<section class="band deep" id="open" data-stop="Still open"><h2>What is not good yet</h2><ul><li>Starts, stops, slopes and stairs still use the old recorded movements, adjusted by the game.</li><li>You can't give things from your bag to somebody yet, or compare two of them.</li><li>Grass has no real depth yet.</li><li>Big towns can still dip well below 60 frames a second while they load around you.</li><li>In a fight with several against you, one of them sometimes just stands by.</li><li>No frame generation: the engine doesn't have it. DLSS needs an NVIDIA card. FSR is there.</li></ul></section>
<section class="band" id="versions" data-stop="All versions"><h2>Every version</h2><p>Newest first. The numbers below 0.22 were given afterwards; the builds had other names then.</p><table><thead><tr><th>Version</th><th>Date</th><th>What changed</th></tr></thead><tbody>{table}</tbody></table></section>
{js}</body></html>'''
(T/"index.html").write_text(out,encoding="utf-8"); need=sorted(set(re.findall(r"media/([\w.]+)",out))); print(len(rows),"versions"); print(" ".join(n for n in need if not (T/"media"/n).exists()))
