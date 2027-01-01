# Writes docs/tour_0.40.0/index.html (run in the repo with any Python 3). Films and pictures lie in its media folder; what is missing is listed.
import re, pathlib, html, shutil
wt=pathlib.Path("."); T=wt/"docs/tour_0.40.0"; M=T/"media"; M.mkdir(parents=True,exist_ok=True)
old=(wt/"docs/tour_0.11.1/index.html").read_text(encoding="utf-8")
css=re.search(r"<style>.*?</style>",old,re.S).group(0).replace("</style>",""".pages{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,440px),1fr));gap:22px;margin-top:28px}
table{border-collapse:collapse;width:100%;margin-top:22px}td,th{text-align:left;padding:11px 16px 11px 0;border-top:1px solid #b07f3655;vertical-align:top}th{color:var(--gold);font-weight:500}td:first-child{color:var(--gold)}
.ver td:first-child,.ver td:nth-child(2){white-space:nowrap}.ver td:nth-child(2){color:var(--dim)}.ba td{width:42%}.ba td:first-child{width:16%}
.laws{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,330px),1fr));gap:20px;margin-top:28px;counter-reset:l -1}.laws div{border-top:1px solid #b07f3699;padding-top:12px}.laws b{display:block;color:var(--gold);font-size:22px;font-weight:500;margin-bottom:6px}.laws i{color:var(--dim);font-style:normal;display:block;margin-top:8px}
.grow{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,300px),1fr));gap:18px;margin-top:28px}.grow figcaption b{color:var(--gold);font-weight:500}</style>""")
js=re.search(r"(<nav.*)</body>",old,re.S).group(1)
used=set()
def take(n,src):
    if not (M/n).exists() and (wt/src).exists(): shutil.copy(wt/src,M/n)
def film(n,cap,label): return f'<figure><video src="media/{n}.mp4" poster="media/{n}.jpg" muted loop playsinline controls preload="none" aria-label="{html.escape(label)}"></video><figcaption>{cap}</figcaption></figure>'
def pic(n,cap): return f'<figure><img src="media/{n}.jpg" alt="{html.escape(re.sub("<.*?>","",cap))}" loading="lazy"><figcaption>{cap}</figcaption></figure>'
for n in ["CrimsonPro.ttf","OFL-CrimsonPro.txt","crest.png"]: take(n,"docs/tour_0.38.0/media/"+n)
S="docs/screenshots/"
for n,src in {"g_town1":"docs/tour_0.11.1/media/h_dec5.jpg","g_town2":"docs/tour_0.11.1/media/h_1_1.jpg","g_town3":"docs/tour_0.11.1/media/h_1_2.jpg","g_town4":"docs/tour_0.11.1/media/square.jpg","g_town5":"docs/tour_0.38.0/media/town.jpg",
  "u_bag1":S+"2026-12-13/tour_0.1.0/ui_bag.jpg","u_bag2":S+"2026-12-26/v140_ui_a_bag.jpg","u_bag3":"docs/tour_0.38.0/media/Tab_bag.jpg","u_map1":S+"2026-12-13/tour_0.1.0/ui_map.jpg","u_map2":S+"2026-12-27/v1111_map.jpg","u_map3":"docs/tour_0.38.0/media/map.jpg",
  "u_char1":S+"2026-12-13/tour_0.1.0/ui_character.jpg","u_char2":"docs/tour_0.38.0/media/Tab_character.jpg","u_hud1":S+"2026-12-13/tour_0.1.0/ui_hud.jpg",
  "ground":"docs/tour_0.38.0/media/ground.jpg","hair":"docs/tour_0.38.0/media/hair.jpg","holding":"docs/tour_0.38.0/media/holding.jpg","climbing":"docs/tour_0.38.0/media/climbing.jpg","crew":"docs/tour_0.38.0/media/crew.jpg","boarding":"docs/tour_0.38.0/media/boarding.jpg","board":"docs/tour_0.38.0/media/board.jpg","deal":"docs/tour_0.38.0/media/deal.jpg",
  "tropic":"docs/tour_0.38.0/media/tropic.jpg","desert":"docs/tour_0.38.0/media/desert.jpg","volcano":"docs/tour_0.38.0/media/volcano.jpg","shipyard":"docs/tour_0.11.1/media/shipyard.jpg","places":"docs/tour_0.11.1/media/places.jpg","sneak":"docs/tour_0.11.1/media/sneak.jpg"}.items(): take(n+".jpg",src)
take("sneak.mp4","docs/tour_0.11.1/media/sneak.mp4")
def band(i): return ["","wine","deep"][i%3]
k=[0]; stops=[]
def stop(title,short,n,cap,label,text,items,extra=""):
    k[0]+=1; i=k[0]
    stops.append(f'<section class="band {band(i)}" id="s{i}" data-stop="{i}. {short}"><div class="stop{" flip" if i%2==0 else ""}">{film(n,cap,label)}<div><p class="n">Stop {i}</p><h2>{title}</h2><p>{text}</p><ul>{"".join(f"<li>{x}</li>" for x in items)}</ul></div></div>{extra}</section>')
N="<b>New:</b> "
stop("Washed ashore","The first morning","town","Typed by hand, answered at once: which way is the dock?","The player crosses a town, asks somebody the way and runs on",
 "You wake up on a small island with nothing. Somebody waves. From then on the game tells you one thing to do at a time: walk, talk, fight a little, earn a few coins, learn to sail. When you reach a second island, the lessons stop and the world is yours.",
 ["Press <b>T</b> to talk to whoever you look at, then type anything you like.","Ask the way, haggle, beg, bet, threaten, hire. People answer in their own words.","People only know what they saw or were told. If nobody told them, they don't know.",N+"ask <i>where is the baker?</i> or <i>who is Mira?</i> and you get a real answer, street by street. Some people are vague, and always the same people."])
stop("Finding the right person","Quests","menus","Every page of the new menu. Quests are the second one.","Turning the pages of the game menu with a key",
 "Somebody gives you a parcel for a person you have never met. Before, a mark stood right on that person. Now you do what you would do in a real town: you search, and you ask.",
 [N+"the map shows a circle: they are somewhere in there. Each good answer makes it smaller.",N+"you hand things over yourself, to the person, from your bag.",N+"every job, story and letter is in one list. Only the one you follow shows on the left of the screen.","Stories grow out of what really happened on an island: a raid, a theft, a killing. There are 28 ways they can end."],
 '<div class="pics two">'+pic("board","Notice boards hold real jobs. Other people take them too, if you wait.")+pic("deal","Every deal shows what you give and what you get.")+'</div>')
stop("A town on a hill","Towns","hills","Up through a town to the tower it is known by.","The player runs uphill through a town to a tall stone monument",
 "Towns used to stand on flat ground like toy houses on a table. Now the ground rolls, streets climb, and every town has a high point.",
 [N+"each town has its own monument, put together by the computer from a number. No two are the same.",N+"houses stand a little crooked, each with its own roof, windows and height.",N+"paving stones are rounded, wall stones are rough, and roofs are laid tile by tile.","Thirteen kinds of land, each with its own way to build, grow and dress."],
 '<div class="pics">'+pic("tropic","Thatched roofs in the tropics.")+pic("desert","A desert street.")+pic("volcano","Black stone on a volcano.")+'</div>')
stop("Who carries your cargo?","Trade","loads","Bought, and now somebody has to carry it.","People carry crates from a trader's store to a boat",
 "You buy ten bales of cloth. In most games they jump into your ship. Here somebody picks them up, walks down to the dock and puts them in the hold.",
 [N+"your crew or people from the town carry each load. If the ship leaves early, the rest stays behind and you get that money back.","Every coin comes from somebody's purse, and every loaf from somebody's field.","If a town runs out of grain, food gets dear and people go hungry. Bring some, and you are paid well.","Buy cheap on one island, sell dear on another. You only know the prices you have seen."])
stop("Up any wall","Climbing","climb","A townsman goes up a house, then you do.","A person climbs the wall of a house up to its roof",
 "Any wall, cliff or mast can be climbed. The others can do it too. Running onto a roof doesn't make you safe.",
 ["Run at a wall and press <b>Space</b>. Low things you simply jump over.","Feet stay where they stand, and people lean into a hill.",N+"balconies hold your weight, and you climb round them instead of through them.","A blow makes a climber fall, and a long fall hurts."],
 '<div class="pics two">'+pic("climbing","The game works out every hold before somebody starts.")+pic("holding","Everything is held its own way: cutlass, pistol, pike, musket, axe, spade.")+'</div>')
stop("Gold and red","Fighting","fight","A gold flash: parry. A red flash: get out of the way.","A sword fight with parries and dodges",
 "Most fights have a reason, and many can be talked out of. If not, watch the lights. Gold means you can stop the blow. Red means you can't.",
 ["<b>Q</b> parry or guard, <b>F</b> strike, <b>V</b> heavy blow, <b>Ctrl</b> dodge.",N+"<b>X</b> keeps your eyes on one of them. (<b>Tab</b> is the menu now.)","Dodge twice to roll. Run and crouch to slide.",N+"they can parry each other, run out of breath, run out of bullets, pick up a better sword, and bandage a wound."])
stop("He gives up","Mercy","mercy","Beaten, he goes down on his knees. What now?","A beaten man kneels, and the player decides what to do",
 "Before, somebody you beat fell asleep and got up again a few hours later. That is over. Whoever runs out of health is dead, and stays dead. So most people give up before that, and so can you.",
 [N+"let them go, take their purse, tie them up, or bring them to the Marines. They will remember it.",N+"the dead are carried to a real grave, and their family knows.",N+"if a trader dies, a neighbour or a cousin takes over the shop after some days.","Whoever saw you do it can tell others. Word travels as fast as a ship."])
stop("Things break","Breaking things","smash","A hammer, a grenade, and what is left.","The player smashes a barrel and blows up a market stall",
 "If you hit a barrel hard enough, it breaks. The same goes for stalls, doors, walls, trees and whole houses. How hard you must hit depends on what it is made of.",
 [N+"what breaks falls apart into pieces of the same stuff. You can pick them up and use them.",N+"it stays broken. The islanders mend it later with their own wood.",N+"fire spreads to what is near, and rain puts it out.",N+"balls leave holes in ships. Masts fall. Water comes in until somebody stops it."])
stop("Nobody saw that","Sneaking","sneak","This film is from version 0.11.1. Sneaking itself has not changed much.","The player sneaks up behind somebody",
 "Press <b>C</b> to crouch. People have eyes in front, not behind. They see less in the dark and in tall grass, and they hear a loud step.",
 ["Lift a purse, throw a stone to lure somebody away, hide in hay.",N+"thieves do it too. Your purse is not safe in every street.",N+"doors are locked at night. You can pick the lock or break the door.","Stolen things are missed, and the Marines ask who saw something."])
stop("Your boat","Sailing","sail","Out from the dock, sail up, away.","The player runs down a dock, boards a boat and sails out",
 "Wind, waves and currents push your boat as they would a real one. While you learn, a line on the screen tells you which key to press.",
 ["<b>W</b> sails, <b>A</b> and <b>D</b> steer, <b>X</b> and <b>Z</b> pull the sail in or let it out.","<b>Shift</b> makes time run faster, up to 75 times. It stops by itself when something is in the way.",N+"ships are pulled to the dock with ropes. They no longer jump there.",N+"if your ship sinks, she is lost. She lies on the sea floor, with what was in her."],
 '<div class="pics two">'+pic("shipyard","Ships are built in yards, rib by rib, out of an island's own wood.")+pic("places","Old ruins and landmarks. Each island has its own past.")+'</div>')
stop("The people aboard","Crew","deck","Let go of the wheel, and she sails on.","The player leaves the helm and walks about the deck",
 "Your crew are people you met and hired. They want pay, food and something to do. Treat them badly, and one day they may take your ship.",
 ["Press <b>B</b> to give an order, or type it in your own words: <i>you two guard the boat, the rest come with me</i>.",N+"a page in the menu shows each of them: how they feel, what they cost, and their place on the ship.",N+"they walk to the ship and climb aboard. A cannon only fires if somebody stands at it.",N+"cannonballs are made of iron, and you can run out of them."],
 '<div class="pics two">'+pic("crew","The order wheel.")+pic("boarding","Boarding: over the side on ropes.")+'</div>')
stop("A bad day at sea","Storms","storm","Rain, high seas, water over the side.","A small boat in a storm",
 "First come the clouds, then the wind, then the rain. The sea grows slowly and calms down slowly.",
 ["The waves you see are the waves that lift your boat.","A small boat hardly gets forward against them. Find a harbour.","You see the lightning first. The longer you wait for the thunder, the further away it is."])
stop("Into the water","The shore","shore","Into the waves and out for a swim.","The player runs across a beach into the waves and swims",
 "Waves slow down near the beach, stand up, break and run back. Stand in them and they pull at your legs.",
 ["Hold <b>Ctrl</b> to dive. Watch your breath.",N+"sunken ships lie on the sea floor, and you can swim down to those in shallow water.",N+"cargo floats about after a ship goes down. Haul it in.",N+"the others can dive now too, and they can drown."])
stop("The map","The map","map","Search, zoom, hold the button, and you are there.","Zooming and searching on the map, then travelling",
 "The map shows what you have seen or heard of. It is drawn from the real islands, down to single houses.",
 [N+"no more page at the side: the map fills the screen, with one search line on top. It understands bad spelling.",N+"every kind of place has its own sign.",N+"hold the right mouse button on a place you have been to for a second and a half, and you travel there.",N+"people you met are on it too, wherever they are right now."])
stop("Rain at night","Night","night","Lit windows, lanterns, rain.","A walk through a rainy town at night",
 "Most people are home asleep, in their own beds. The Marines keep watch.",
 ["Lamps and windows are lit by those who live there.","Fewer people about means fewer eyes on you.","Smoke leans with the same wind that fills your sails."])
stop("Snow","Another land","wsnow","A town in the snow.","A walk through a snowy town",
 "Every new game makes a new world: 30 to 39 islands in a sea 200 km wide. Snow, jungle, desert, savanna, volcano and more.",
 ["From a few huts to a city of hundreds of houses.","Each island has its own customs, greetings and feast days.","Snow lies on roofs and on flat ground, not on cliffs."])
laws=[("Nothing exists unless it is really there","No pretend things. A ship on the horizon is a real ship with real people.","Look for the barrel a porter carries: it came from a store that now has one less."),
("Nothing comes from nothing","Things are made out of other things, and nothing is simply gone.","Sink a ship, and her cargo floats up or lies on the sea floor."),
("Nobody goes through solid things","Walls, doors and decks stop people, bullets and looks.","Hide behind a house: they can't see or hit you through it."),
("Nothing jumps from place to place","Everything is carried, or walks, or sails. Only fast travel skips the road, and even then the clock counts the hours.","Buy cargo and follow the people who carry it."),
("You can go back to what you know","Every building, town and person you have met stays on your map.","Search the map for somebody you talked to."),
("Force breaks things","Each material can take so much, and no more.","Try a knife on a stone wall, then a cannon."),
("Everybody can do what you can","Climb, steal, heal, throw, trade, follow a treasure map.","Drop a sword in the street and wait."),
("Far away, the same rules in numbers","Islands you are not on are worked out like an account book: food, people, coins.","Come back after a month and see what changed."),
("Near you, the same rules in full","When you arrive, the numbers turn into real people and things.","Count the sacks at a hungry town's market."),
("People you met keep living","They work, eat, move house and grow old friendships, even if you are far away.","Visit somebody from your first island much later."),
("But you forget, slowly","Somebody you asked the way once fades from your memory. Friends and enemies stay.","That also keeps the game from filling up."),
("No knockouts","No health means dead, for everybody, and for good.","So people give up. Accept it or not: that is up to you."),
("Movement is real movement","Weight, slopes, water and wind decide how a body moves.","Watch somebody walk uphill, then down.")]
lawbox="".join(f"<div><b>{i}. {a}</b>{b}<i>Try it: {c}</i></div>" for i,(a,b,c) in enumerate(laws))
before=[("How it looks","",""),
("Ground","Good pictures of stone, lying flat. Real blades of grass near you.","Every paving stone is its own shape, and real small things lie about: leaves, shells, pebbles."),
("Towns","Flat ground, straight houses.","Hills, crooked houses, gardens behind them, fences, hen houses, and a monument of its own."),
("Walls and roofs","Bricks and stones that stick out a little near you. Flat roofs of painted tiles.","Rough stones, and roofs laid tile by tile, with deeper shade."),
("People","Good faces, but feet that slid, and things lying on the back of the hand.","Feet that stay where they stand, hands that hold things properly, softer hair, folds in the clothes."),
("Air and light","Some smoke and leaves.","Smoke, petals, ash, butterflies, morning mist. Weather that grows and fades."),
("How the world works","",""),
("Losing a fight","You fall asleep and wake up later. So do they.","Dead is dead. People give up, get tied up, are buried."),
("Money","Coins could appear out of nowhere.","Every coin has an owner. Rich islands pay taxes, poor ones get help."),
("Goods","They jumped from shop to ship.","Somebody carries them."),
("Other people","They could do some of what you do.","They can do nearly all of it."),
("Jobs","They waited for you for ever.","Others take them. Jobs come from what an island really needs."),
("Stories","Short errands.","Long stories from true events, with suspects, clues and 28 ends."),
("Breaking things","Only houses, by cannon.","Nearly everything, by anything strong enough."),
("Your crew","Figures standing on deck.","Real people with wages, food, moods and posts. They can rebel."),
("How you use it","",""),
("Menu","Esc opened a gold and red book of pages.","Tab opens the menu, Esc the settings. One dark colour, thin lines, hardly any ornament."),
("Map","A picture with a list beside it.","Fills the screen. One search line. Hold a button to travel."),
("Your character","Numbers on a page.","You stand there in person, with what you carry, a tree of skills, and a page for your crew."),
("On screen","Every quest at once.","Only the one you follow, and an area to search instead of an exact spot."),
("Talking","Choose a line, or type.","You type first. Simple things are answered at once, without waiting for the AI."),
("Fast sailing","Not possible.","Up to 75 times, and it stops by itself for danger.")]
rows_=""
for a,b,c in before: rows_+= f'<tr><th colspan="3" style="font-size:24px;padding-top:30px;border:0">{a}</th></tr><tr><th></th><th>Last big tour, 0.11.1 (27 December)</th><th>Now, 0.40</th></tr>' if b=="" else f"<tr><td>{a}</td><td>{b}</td><td>{c}</td></tr>"
steps=[("First steps","29 November","A grey field, one person, a sea, two islands and a boat. In the same days: saving, a clock, memory, talking, fighting, sailing."),
("People and work","30 November to 1 December","People answer in their own words, with an AI that runs on your own computer. Jobs, a shop, a bag, a crew, a house."),
("A sea that makes itself","4 to 7 December","The islands built by hand are replaced by a world made from a number. Towns, rivers, a map, pirates, Marines, flags, day and night."),
("The first alpha","10 December, 0.0.3","A deck to walk on, cannons to aim, boarding, climbing, raids."),
("Real water","12 December, 0.0.4 to 0.0.9","Waves that carry you, currents, storms, wrecks, waterfalls. The biggest town gets eight times faster."),
("Talk them into it","13 December, 0.0.10 to 0.1.0","Convince somebody to do your dirty work, and get caught for it. Levels. The first version for Windows."),
("The art pass","14 to 17 December, 0.2","Real materials, trees, cliffs, houses built by rules, brick by brick. Treasure maps, bounty hunters, cargo."),
("The realism pass","25 December, 0.3","New people with real movement, a character maker, furnished rooms, real grass."),
("Gold and velvet","26 December, 0.4 and 0.5","Carved gold menus. Reflections. One wind for grass, sails and coats. Ships built plank by plank."),
("Nothing from nowhere","26 December, 0.6 to 0.10","Shipyards, wood, purses. 150 sounds. Every fight gets a reason. Landmarks. Sneaking."),
("The last big tour","27 December, 0.11","Seven times faster talking, real shooting, better boarding."),
("Sea and sky","27 to 28 December, 0.12 to 0.20","A sea that follows the wind, surf, weather that grows. A guided first day. Crews that live aboard and can rebel. Sea fights. Convince anybody of anything."),
("Orders and clear words","28 to 29 December, 0.21 to 0.26","Give orders in your own words. Bigger letters, a loading bar that tells the truth. Every deal shown in a box. Boards and shops that live."),
("A fair purse","29 December, 0.27 to 0.29","Money becomes a closed circle. Climb any rock. Dodging rebuilt. Lights that flash on time."),
("Many lands, long stories","29 to 30 December, 0.30 to 0.33","Every kind of island gets its own ground and houses. Stories with suspects. Bigger towns, more islands."),
("Hands, feet and depth","30 December, 0.34 to 0.38","Feet that stand still. Things held properly. Walls and ground with real depth. Others climb too."),
("A fuller world","1 January, 0.39","Real paving stones, gardens, fences, barrels and bushes. The ground no longer shines like a mirror."),
("The laws","1 January, 0.40","Thirteen rules the whole world follows. New menus and map. Towns on hills, each with a monument of its own.")]
timeline="".join(f"<div><dt>{a}<br><span style='color:var(--dim);font-size:16px'>{b}</span></dt><dd>{c}</dd></div>" for a,b,c in steps)
V=(wt/"docs/VERSIONS.md").read_text(encoding="utf-8"); rows=[]
for l in V.splitlines():
    c=[x.strip() for x in l.strip().strip("|").split("|")]
    if len(c)>=4 and re.match(r"0\.\d+\.\d+$",c[0]): rows.append(c)
rows.sort(key=lambda c:[int(x) for x in c[0].split(".")],reverse=True)
table="".join(f"<tr><td>{c[0]}</td><td>{c[2]}</td><td>{html.escape(' | '.join(c[3:]))}</td></tr>" for c in rows)
pages=[("s_quests","<b>Quests.</b> Everything you have taken on. Follow one, show it on the map, or give it up."),("s_bag","<b>Bag.</b> What you carry, as pictures. Use it, hold it, drop it."),("s_loadout","<b>Character, loadout.</b> What hangs on your belt, and what it can do."),("s_skills","<b>Character, skills.</b> A tree that grows with what you do: fists, blades, guns, and your body."),("s_you","<b>Character, you.</b> Your looks, your flag, your strength and your ship."),("s_crew","<b>Crew.</b> Who sails with you, how they feel, and their place aboard."),("s_prices","<b>Prices.</b> It fills up with what traders have shown you. Here it is still empty."),("s_fame","<b>Fame.</b> Who is feared at sea, and what is said of you."),("s_settings","<b>Settings, with Esc.</b> Saving, loading, graphics from low to ultra.")]
ctl=eval(re.search(r'"CONTROLS_TEXT": (".*")',(wt/"data/text/en.json").read_text(encoding="utf-8")).group(1)); keys=""
for l in ctl.split("\n"):
    if " | " not in l: keys+=f"<h3 style='margin-top:30px'>{html.escape(l)}</h3>"; continue
    keys+="<dl>"+"".join("<div><dt>%s</dt><dd>%s</dd></div>"%tuple(html.escape(y) for y in (x.split(": ",1)+[""])[:2]) for x in l.split(" | "))+"</dl>"
def grow(l): return '<div class="grow">'+"".join(f'<figure><img src="media/{n}.jpg" alt="{html.escape(re.sub("<.*?>","",c))}" loading="lazy"><figcaption>{c}</figcaption></figure>' for n,c in l)+"</div>"
out=f'''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Dead Reckoning 0.40 tour</title>
{css}</head><body>
<header class="hero" id="start" data-stop="Start"><video src="media/hills.mp4" poster="media/hills.jpg" muted loop playsinline preload="metadata" aria-label="Running up through a town to its monument"></video>
<div><img class="orn" src="media/crest.png" alt=""><h1>Dead Reckoning</h1><p>A tour of version 0.40: what the game is, how it grew, what changed, the laws its world follows, and how to play it.</p>
<p style="font-size:17px;color:var(--dim)">The films are the real game. A small program plays it with the same keys and mouse you would use, and you see them at the bottom left. Some moments were set up for the film. Use the bar below or the arrow keys.</p></div></header>
<section class="band" id="what" data-stop="What it is"><h2>A pirate world that goes on without you</h2>
<p>You are one person in a big sea. Be a trader, a pirate, a Marine, a thief, or a captain with your own flag. The world does not wait for you. Ships sail, towns go hungry or grow rich, people make friends and enemies, and they remember what you did.</p>
<div class="nums"><div><b>1,000,000</b><span>people at most in one world</span></div><div><b>200 km</b><span>of sea, with 30 to 39 islands</span></div><div><b>{len(rows)}</b><span>versions in 34 days</span></div><div><b>13</b><span>laws that everything follows</span></div></div></section>
<section class="band wine" id="grew" data-stop="How it grew"><h2>How it grew</h2><p>The same game, from an empty field to now. First in pictures: a town.</p>
{grow([("g_town1","<b>5 December.</b> Boxes with doors."),("g_town2","<b>13 December, 0.1.</b> Streets, trees, the first light."),("g_town3","<b>17 December, 0.2.</b> Bricks, tiles and glass."),("g_town4","<b>27 December, 0.11.</b> The last big tour: real people, real grass."),("g_town5","<b>30 December, 0.38.</b> Depth in the ground, things held properly."),("hills_1","<b>1 January, 0.40.</b> Hills, rough stone, and a monument.")])}
<dl style="margin-top:44px">{timeline}</dl></section>
<section class="band deep" id="ui" data-stop="Old and new menus"><h2>How the menus changed</h2><p>Three times the menus were thrown away and made again. First old paper. Then carved gold and red velvet, all drawn for this game, which was beautiful but too much. Now one dark see-through colour, thin lines, and gold only for what matters.</p>
<h3 style="margin-top:34px">The bag</h3>{grow([("u_bag1","<b>13 December.</b> A list on old paper."),("u_bag3","<b>30 December.</b> Gold and velvet."),("s_bag","<b>Now.</b> Pictures of the things, and what they can do.")])}
<h3 style="margin-top:34px">You</h3>{grow([("u_char1","<b>13 December.</b> Words and numbers."),("u_char2","<b>30 December.</b> The same in gold."),("s_loadout","<b>Now.</b> You, with everything you carry.")])}
<h3 style="margin-top:34px">The map</h3>{grow([("u_map1","<b>13 December.</b> A list beside a drawing."),("u_map2","<b>27 December.</b> The real islands, and a page at the side."),("map","<b>Now.</b> Nothing but the map and one search line.")])}</section>
<section class="band" id="since" data-stop="Since the last tour"><h2>What changed since the last big tour</h2><p>That tour showed version 0.11.1, five days ago. Since then the game has had {len([r for r in rows if [int(x) for x in r[0].split('.')]>[0,11,1]])} more versions.</p>
<table class="ba"><tbody>{rows_}</tbody></table></section>
<section class="band wine" id="laws" data-stop="The 13 laws"><h2>The 13 laws of the world</h2><p>A real world has rules nobody can break. If you put a cup on a table, it stays there. Most games cheat a little: things pop up, people walk through walls, goods fly into your bag. This game tries not to. These thirteen rules stand above everything else in it.</p>
<div class="laws">{lawbox}</div><p style="margin-top:34px">Only the greatest fighters may bend them a little. And the laws are not finished: the list near the end says where the game still cheats.</p></section>
<section class="band deep" id="how" data-stop="How the world thinks"><h2>How can a computer run a million people?</h2><p>It doesn't watch all of them closely. Think of a theatre. On the stage, where you are, every person is real: they walk, talk, eat and get wet. Behind the curtain the other islands are kept in a big book: so many people, so much food, so many coins. When you sail there, the book opens, and the numbers become people with names, houses and things in their hands. When you leave, they become numbers again, and nothing is lost on the way.</p>
<ul><li><b>People you met are special.</b> They keep their own page in the book, wherever you are.</li><li><b>The AI only speaks.</b> It finds the words. What really happens is decided by the rules, so nobody can promise you something that isn't there.</li><li><b>A new world each time.</b> One number decides every hill, house, name and flag. The same number makes the same world.</li></ul></section>
{"".join(stops)}
<section class="band" id="menus" data-stop="Every menu"><h2>Every menu</h2><p>Press <b>Tab</b>. Turn the pages with <b>Q</b> and <b>E</b>. The map is the first page, and you have seen it above.</p><div class="pages">{"".join(pic(a,b) for a,b in pages)}</div></section>
<section class="band wine" id="look" data-stop="Close up"><h2>A closer look</h2><div class="pics two">{pic("ground","Ground with depth: joints between stones lie really further in.")}{pic("hair","Hair of single strands, moved by the same wind as the sails.")}</div></section>
<section class="band deep" id="keys" data-stop="Keys"><h2>Keys</h2>{keys}</section>
<section class="band" id="speed" data-stop="Speed"><h2>How fast it runs</h2><p>Measured on 1 January on the computer it is made on (Radeon RX 5700 XT, 1920 x 1080, Low graphics, a million people). More pictures in a second is smoother. 60 is good.</p>
<table><tbody><tr><th></th><th>0.39</th><th>0.40</th></tr><tr><td>Walking in the first town</td><td>153 to 162</td><td>168 to 170</td></tr><tr><td>The biggest town, once it has loaded</td><td>116 to 118</td><td>151 to 165</td></tr><tr><td>The biggest town, the first seconds after you arrive</td><td>95 to 97</td><td>45 to 46</td></tr></tbody></table></section>
<section class="band wine" id="open" data-stop="Still open"><h2>What is not good yet</h2><ul><li>In the first seconds in a very big town the game slows down.</li><li>The laws still have gaps. Nobody can empty your own chest yet, and things you have fitted to your ship are finished at a click.</li><li>On a gamepad some things have no button yet: orders to the crew, map layers, map search.</li><li>People start, stop and take stairs with older movements.</li><li>In a fight against several, one of them sometimes just stands there.</li><li>Nobody has played this version for long yet. Something will be wrong somewhere.</li></ul></section>
<section class="band deep" id="versions" data-stop="All versions"><h2>Every version</h2><p>Newest first. The early numbers were given afterwards; those versions had other names then.</p><table class="ver"><thead><tr><th>Version</th><th>Date</th><th>What changed</th></tr></thead><tbody>{table}</tbody></table></section>
{js}</body></html>'''
(T/"index.html").write_text(out,encoding="utf-8"); need=sorted(set(re.findall(r"media/([\w.]+)",out))); print(len(rows),"versions"); print("missing:"," ".join(n for n in need if not (M/n).exists()))
take("../pack.py","docs/tour_0.38.0/pack.py")
