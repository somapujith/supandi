# Art prompts

Every image Codex generates for the game is recorded here: the file, the date, and the prompt. Style rules are in `SORRY_BOSS_GAME_DESIGN.md` section 19.

## Shared style block
Original bright 2D cartoon character art for a comedy card game, with thick clean dark outlines, flat colour and soft cel shading. Big expressive faces and a warm, saturated palette of marigold, teal, coral and cream. Full body, front three-quarter view, centred, on a plain flat light-cream background. One character only. No text, letters, logos or watermark. The character must be original and must not resemble any existing comic character or the Tinkle comics art style.

## Heroes (2026-12-03, batch 1)
- `heroes/helper.png`: The Helper. A short, round, cheerful young office intern with rolled-up shirt sleeves, an oversized lanyard ID badge, a comically too-big striped tie and a notepad in hand. A pencil is tucked behind one ear, and the intern has eager wide eyes and a big hopeful grin, mid-salute as if saying "Yes, Boss!"
- `heroes/hunter.png`: rejected and regenerated. The first version (lanky build, pith helmet, curled moustache, rifle) was too close to an existing Tinkle hunter. See batch 2.
- `heroes/minister.png`: rejected and regenerated. The first version (curled moustache, long traditional vest) was too close to an existing Tinkle minister. See batch 2.

## Act 1 enemies (2026-12-03)
Shared style block, plus: the enemy faces left in a three-quarter view (enemies stand on the right of the screen, facing the heroes). Silly rather than scary.
- `enemies/stubborn_goat.png`: Stubborn Goat. A scruffy, smug goat with a tiny clip-on visitor badge, chewing a mouthful of office paperwork, with loose papers fluttering around its hooves.
- `enemies/angry_customer.png`: Angry Customer. A red-faced, clean-shaven customer in a loud patterned shirt, waving a crumpled receipt overhead, with steam puffing from their ears.
- `enemies/leaky_tap.png`: Leaky Tap. A living brass office tap with a grumpy face, dripping water from its spout into a small puddle and a tipped-over bucket.
- `enemies/rival_clerk.png`: Rival Clerk. A smug, clean-shaven office clerk with a too-perfect hair part and sleeve garters, hugging a tall stack of files and smirking sideways.
- `enemies/pigeon.png`: Office Pigeon. A plump, puffed-up grey city pigeon holding a stolen ballpoint pen in its beak, with one feather sticking out.
- `enemies/the_auditor.png`: The Auditor (Hard Job). A tall, stern, clean-shaven auditor in a grey cardigan, holding a giant red pen like a sword and a magnifying glass. One eye is enlarged by the glass.
- `enemies/runaway_bull.png`: Runaway Bull (Hard Job). A big, snorting cartoon bull with a swivel office chair stuck on its horns, pawing the ground with steam from its nostrils.
- `enemies/the_inspector.png`: The Inspector (Boss Job). A towering, clean-shaven inspector in a long beige trench coat and peaked cap, holding an enormous clipboard covered in red ticks, with a whistle on a cord and a disapproving glare.

## Heroes (2026-12-03, batch 2)
- `heroes/hunter.png`: The Hunter. A short, stocky, clean-shaven would-be adventurer with no moustache and no beard. He wears a floppy bucket hat covered in souvenir badges and a cargo vest with far too many pockets, and has binoculars around his neck. His chest is puffed out with pride while his knees visibly wobble. He holds a toy cork popgun with the cork dangling on a string. No pith helmet.
- `heroes/minister.png`: The Minister. A tall, clean-shaven chief of paperwork with no moustache and no beard. He wears a sharp modern three-piece grey suit with a bright bow tie, has a slick side-parted hairstyle and a smug, knowing half-smile, and carries rubber stamps on a lanyard. He holds a clipboard in one hand and steeples the fingers of the other. No turban, no long traditional coat.
- `heroes/crow.png`: The Crow. A scruffy, clever grey-and-black hooded crow wearing a tiny courier cap, with a small satchel spilling buttons, keys and bottle caps. It stands on two feet with its head cocked curiously and one wing raised as if pointing at something shiny.

Note: rival_clerk.png and the_inspector.png face right; the UI mirrors them (flip_h) so they face the heroes.

## Office background (2026-12-03, built-in imagegen)
- `backgrounds/office.png`: Use case: illustration-story. Asset type: one wide 16:9 background for the original comedy deckbuilder Sorry Boss. Primary request: cheerfully chaotic town office, no characters, no text. Original bright 2D cartoon, thick clean dark outlines, flat colour and soft cel shading. Warm saturated marigold, teal, coral and cream, matching the game's existing friendly cartoon art. Wide establishing view of a small town administrative office: wonky filing cabinets, desks stacked with blank paperwork, a desk fan, potted plant, scattered folders and a sunlit window. Keep the centre foreground open for a battle interface and character portraits; office clutter mostly toward edges and back wall. Playful, welcoming daylight, clean readable forms. Landscape 16:9. No people, animals or other characters. No text, letters, numbers, signage, logos or watermarks. Entirely original, must not resemble any existing comic franchise or the Tinkle comics art style.

## Combat icons (2026-12-03, Codex job A)
Generated one shared atlas to conserve the team quota, then extracted eighteen individual 280 x 280 PNGs on a plain cream background. No text is embedded. Individual files in reading order:

- `icons/intent_attack.png`: a coral clenched cartoon glove hitting a small marigold impact burst
- `icons/intent_defend.png`: a blue teal rounded shield with a cream rim
- `icons/intent_buff.png`: a marigold upward arrow with a tiny sparkling star
- `icons/intent_debuff.png`: a coral downward arrow with a small drooping curl
- `icons/intent_mishap.png`: a tipped coral coffee mug spilling coffee
- `icons/status_focus.png`: a teal bullseye with one marigold dart precisely in its center
- `icons/status_steady.png`: a sturdy teal anchor with cream highlight
- `icons/status_distracted.png`: a wandering coral eye with a little loose swirl
- `icons/status_rattled.png`: a coral bell with small trembling marks
- `icons/status_fumbling.png`: two clumsy cream cartoon hands dropping a marigold pencil
- `icons/status_bravado.png`: a puffed marigold cartoon rooster chest feather medal
- `icons/status_trapped.png`: a closed teal spring clamp trap with coral pressure plate
- `icons/status_shiny.png`: a polished marigold gold button with three sparkles
- `icons/status_take_it_literally.png`: a teal magnifying glass inspecting a blank cream paper
- `icons/kind_power.png`: a marigold lightning bolt in a teal circle
- `icons/kind_trait.png`: a coral fingerprint whorl on a cream oval badge
- `icons/kind_perk.png`: a marigold gift box with teal bow
- `icons/kind_passive.png`: a teal cog with a cream center

## Exact generation prompt

Create a production game UI icon atlas, EXACTLY 6 columns by 3 rows of equal square cells, eighteen icons total, a single icon centered in each cell with wide safe padding. Plain uniform warm cream background #fff4df, no grid lines. Bright original cartoon game art, very thick clean dark brown outlines, flat warm marigold/teal/coral/cream colours, soft cel shading, bold simple silhouettes readable at 24px, no text, letters, numbers, logos, watermarks or characters from comics. Square overall image. Each cell is one standalone isolated symbol. In reading order left to right then top to bottom: 1: a coral clenched cartoon glove hitting a small marigold impact burst; 2: a blue teal rounded shield with a cream rim; 3: a marigold upward arrow with a tiny sparkling star; 4: a coral downward arrow with a small drooping curl; 5: a tipped coral coffee mug spilling coffee; 6: a teal bullseye with one marigold dart precisely in its center; 7: a sturdy teal anchor with cream highlight; 8: a wandering coral eye with a little loose swirl; 9: a coral bell with small trembling marks; 10: two clumsy cream cartoon hands dropping a marigold pencil; 11: a puffed marigold cartoon rooster chest feather medal; 12: a closed teal spring clamp trap with coral pressure plate; 13: a polished marigold gold button with three sparkles; 14: a teal magnifying glass inspecting a blank cream paper; 15: a marigold lightning bolt in a teal circle; 16: a coral fingerprint whorl on a cream oval badge; 17: a marigold gift box with teal bow; 18: a teal cog with a cream center. All symbols strictly contained in their own cell, evenly sized, generous margins. Do not draw cell labels. This sheet will be cropped into eighteen individual square icon images.

## Card frames and back (2026-12-03, Codex job B)
Generated as one five-column atlas, then extracted into five equal-width PNG assets without repainting. Generator: built-in image_gen. No text is baked into the art.

## Prompt

Create a production 2D card-game FRAME SPRITE SHEET, precisely 5 equal vertical columns in one wide image. Each column holds one complete upright card, all exactly identical dimensions, touching their column boundaries, no gaps, no perspective. Overall image aspect 3:1. Left to right: coral red attack frame, teal green skill frame, marigold gold power frame, smoky lavender mishap frame, teal-and-marigold card BACK. Original bright cartoon game about a chaotic town office: thick clean dark brown outlines, flat colour, soft cel shading, cream paper, tasteful ornate rounded corners, tiny original stationery motifs only around outer border. For each of the first FOUR cards, use exact same layout: blank cream title strip at 4-20% height; empty pastel illustration window at 22-48% height; completely empty cream text panel at 51-93% height. Border thickness about 4% width. Keep title and text area completely empty, no symbols in panels. Fifth card back has centered abstract rosette of blank envelopes and paperclips with symmetrical decorative corners. Absolutely NO text, letters, numbers, typography, logos, watermarks, characters, weapons, or Tinkle references. Crisp flat front-view game asset sheet, not a product photograph. Save local generated output for project use.

## Outputs

- `cards/frame_attack.png` — first column, coral.
- `cards/frame_skill.png` — second column, teal.
- `cards/frame_power.png` — third column, marigold.
- `cards/frame_mishap.png` — fourth column, lavender.
- `cards/card_back.png` — fifth column, office stationery rosette.

## Room, map and menu art (2026-12-03, Codex job C)
Generated with the built-in image_gen tool, 2026-12-03. All images are original. Menu and victory use the four assets/art/heroes/*.png files as identity references.

## rooms/map.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. No characters. An expansive office corkboard with pale cream pinned blank paper, a long cutaway office building framing the edges, teal and coral pushpins and sparse strings near borders. Quiet low-detail center to overlay a vertical floor route. No drawn map nodes.

## rooms/tea_break.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. No characters. Cozy office tea break nook, steaming ceramic cups and kettle on a small table, biscuits, leafy plant, sunny window, chairs. Inviting warm rest spot, broad composition.

## rooms/supply_room.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. No characters. Cheerful office supply cupboard, orderly shelves of blank folders, staplers, rubber stamps, snack jars and a small shop counter. Broad scene, objects readable.

## rooms/gossip.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. No characters. Office water-cooler corner, blue glass dispenser, paper cups, potted plant, two vacant stools, blank noticeboard with curling papers, inviting secretive atmosphere.

## rooms/rewards.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. No characters. Tidy office desk with a prominent sealed cream envelope, brass paper tray, blank index cards, small wrapped snack and stamp. Rewarding warm sunlight, tidy central still life.

## rooms/run_won.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. The four reference heroes celebrate a completed work day together in the office with confetti and tea. Exactly three clean-shaven humans (short round Helper with cream rolled sleeves coral-marigold tie and teal trousers; short stocky Hunter with badge-covered floppy bucket hat, cargo vest, binoculars, toy cork popgun; tall Minister with dark three-piece suit, coral bow tie, slick side part, clipboard and stamp lanyard) and one grey-black courier crow with tiny teal cap and satchel. Keep all four fully visible.

## rooms/run_lost.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. No characters. An empty office desk at closing time with an open cardboard box holding a plant, a blank badge lanyard and a mug. Empty chair, quiet warm late afternoon, gently comic and hopeful.

## ui/main_menu.png

Original Sorry Boss game illustration, thick clean dark brown outlines, flat saturated marigold, teal, coral and cream, soft cel shading, warm cheerful town office. Match supplied hero references where applicable. No text, letters, numbers, logos, watermarks. Not the Tinkle comics style. Wide 16:9 landscape composition. The four reference heroes arriving together at a cheerfully chaotic town office reception. Exactly the short round cheerful Helper in rolled cream sleeves coral-marigold tie, stocky clean-shaven Hunter in badge-covered bucket hat cargo vest binoculars, tall clean-shaven Minister dark three-piece suit bow tie clipboard, and grey-black courier crow with teal cap satchel. Heroes grouped on the right, left half quieter for game title overlay. No facial hair.

## ui/room_job.png

Original Sorry Boss game map icon: a teal office briefcase. Single large centered object, square 1:1, generous cream background, thick clean dark brown outlines, flat marigold teal coral and cream, soft cel shading. Very readable at 36 pixels. No text letters numbers logos watermark. Not Tinkle comics.

## ui/room_hard_job.png

Original Sorry Boss game map icon: a coral briefcase with two gold lightning bolts. Single large centered object, square 1:1, generous cream background, thick clean dark brown outlines, flat marigold teal coral and cream, soft cel shading. Very readable at 36 pixels. No text letters numbers logos watermark. Not Tinkle comics.

## ui/room_boss.png

Original Sorry Boss game map icon: a marigold executive chair with coral cushion. Single large centered object, square 1:1, generous cream background, thick clean dark brown outlines, flat marigold teal coral and cream, soft cel shading. Very readable at 36 pixels. No text letters numbers logos watermark. Not Tinkle comics.

## ui/room_tea_break.png

Original Sorry Boss game map icon: a steaming cream tea cup on teal saucer. Single large centered object, square 1:1, generous cream background, thick clean dark brown outlines, flat marigold teal coral and cream, soft cel shading. Very readable at 36 pixels. No text letters numbers logos watermark. Not Tinkle comics.

## ui/room_supply_room.png

Original Sorry Boss game map icon: an open teal supply box with blank folders and a stapler. Single large centered object, square 1:1, generous cream background, thick clean dark brown outlines, flat marigold teal coral and cream, soft cel shading. Very readable at 36 pixels. No text letters numbers logos watermark. Not Tinkle comics.

## ui/room_gossip.png

Original Sorry Boss game map icon: two overlapping coral and teal empty speech bubbles. Single large centered object, square 1:1, generous cream background, thick clean dark brown outlines, flat marigold teal coral and cream, soft cel shading. Very readable at 36 pixels. No text letters numbers logos watermark. Not Tinkle comics.

## ui/room_bonus.png

Original Sorry Boss game map icon: a gold sealed envelope with coral ribbon. Single large centered object, square 1:1, generous cream background, thick clean dark brown outlines, flat marigold teal coral and cream, soft cel shading. Very readable at 36 pixels. No text letters numbers logos watermark. Not Tinkle comics.
