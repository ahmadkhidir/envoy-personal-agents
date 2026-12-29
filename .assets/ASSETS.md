# Asset ledger

One section per asset family: prompt block, variants, and slot table. A slot is `Pending` until the
file exists at the recorded path, then `Done`.

## brand — brand mark

**Source:** docs/Envoy/branding.md → Brand Mark & Logo System (informed by Brand Identity, Design Character, and Design System), with the agent-and-route concept from docs/Envoy/overview.md

**Prompt:**
```text
An abstract geometric symbol mark for a personal-agent coordination product: two solid circular nodes, one upper left and one lower right, linked by a single continuous flowing route of even medium weight with rounded caps. The route leaves the upper-left node, curves down through the center in one liquid S-bend, and settles into the lower-right node, its sweep folding into a compact near-closed loop so the two nodes read as a pair of personal agents sharing one path. Balanced, compact silhouette with rounded joins, smooth curves, generous even negative space, and the mark optically centered on a 1:1 square canvas at 512x512 pixels, occupying about three-quarters of the canvas. Rounded, fluid, precise, calm, and trustworthy.

Color: solid lagoon cyan-teal #0891B2, flat uniform fill, on a transparent background. Flat vector construction with clean closed shapes, no gradients, no shadows, no glow, no texture, no text, no lettering, no watermark, no second subject. SVG-ready vector art.
```

| Slot | File | Status |
|---|---|---|
| master | brand/master.png | Done |

## agent-activity-motion — motion

**Source:** branding.md → Asset Style Guide → Motion Direction; screens.md → Shared Assets; screens/03-owner-session.md; screens/05-friend-thread.md

**Prompt:**
```text
Create a 1920x1080, 30 fps, 8-second seamless looping rendered video, 16:9 landscape, with no audio. Frame an abstract macro view of a small network of smooth, rounded nodes on a cool pale neutral background (#EEF3F1) with a soft pale-aqua (#CFFAFE) wash. In one continuous action, a single luminous route line (#0891B2 with a #67E8F9 leading edge and a faint #CFFAFE glow) grows smoothly from a deep-teal rounded node (#083344) at the left third, curves across the frame, and connects to a second deep-teal rounded node at the lower-right third; the route settles, holds briefly, then recedes cleanly back to its starting point. Keep both nodes still. The destination node and the route’s outward direction point toward the lower-right message area, leaving open space beyond it. Use clean, rounded vector-like linework, shallow macro depth of field, restrained soft glow, and very fine grain. The camera makes one slow push-in toward the destination node with a smooth digital glide, calm and slow pacing, then eases back to the opening framing as the route retracts. The first and last frames match exactly for a seamless continuous loop, authored as one loop cycle per instance. Cool lagoon-tinted grade throughout. No text burn-in, no captions, no logos, no watermark, no user interface, and no people.
```

| Slot | File | Status |
|---|---|---|
| master | agent-activity-motion/master.mp4 | Done |

## first-personal-agent-route — illustration

**Source:** branding.md → Asset Style Guide → Illustration Direction; screens/01-sign-in.md → Screen 1: Sign In

**Prompt:**
```text
Flat geometric-organic vector illustration in a landscape 3:2 frame, 1200 by 800 pixels, transparent background. One personal agent, drawn as a single bold rounded node — a deep teal #083344 circle with a thick #083344 outline and a small four-point lagoon #67E8F9 core — sits inside a rounded, flowing enclosure that forms an unbroken boundary around it, drawn with a bold #083344 outline and a soft #CFFAFE fill. The boundary reads as owner-set rules: a continuous calm contour the agent never crosses. Inside it, smooth curved routes in #0E7490 and #0891B2 with #67E8F9 highlights flow between the central agent node and three smaller #68766F friend-agent nodes with #B9C4BF fills, with all routes and smaller nodes kept at half the primary outline weight. The routes bend organically like liquid channels and every route stays inside the boundary. The central route leaves the agent node and sweeps down to the lower edge, ending in a simple solid #0E7490 arrowhead pointed straight down toward the space below the illustration. Secondary details — small #0891B2 dots, short #B9C4BF tick marks along the routes, and a #EEF3F1 inner panel — stay fine and crisp, with no detail thinner than 2 pixels at 1200 by 800. Flat solid fills only: no gradients, no shading, no shadows, no glow, no texture. Calm, modern, trustworthy, rounded shapes with generous negative space. No text, no letters, no numbers, no logos, no watermarks, no people, and no additional agent nodes beyond the four described.
```

| Slot | File | Status |
|---|---|---|
| master | first-personal-agent-route/master.png | Done |

## no-owner-sessions-route — illustration

**Source:** docs/Envoy/branding.md → Asset Style Guide → Illustration Direction; docs/Envoy/screens/02-owner-sessions.md → Declared Assets

**Prompt:**
```text
A flat geometric-organic vector illustration for the empty state of a session list with no sessions yet, on a 4:3 landscape canvas sized 640 × 480 px with a transparent background and all forms fully inside the frame.

A single personal agent node sits left of center: a medium rounded organic pebble filled #EEF3F1 (cool off-white) with a bold #14201F (green-charcoal) outline, one small off-center #0891B2 (teal) inner circle, and a short #67E8F9 (light aqua) curved accent along its lower edge. From the node's right side, one broad ribbon-like route flows rightward in a calm S-curve, filled #CFFAFE (pale aqua) with a bold #0E7490 (deep teal) outline and a #0891B2 centerline. Beside the route near its start, a small #0E7490 goal pennant on a short #14201F post stands upright. The route leads to a slightly smaller rounded-square destination marker at lower right, filled #EEF3F1 with a bold #14201F outline and a centered geometric plus made of two crossed #0891B2 rounded bars, directing the eye down and right toward the new-session action. The composition is open, centered, and uncluttered, with clear space at every edge.

Style: flat geometric-organic vector with solid fills and crisp rounded joins and caps. Line hierarchy at 640 × 480: bold 8 px outlines on the main forms, 6 px on the route, and 4 px for the flag post, centerline, and smallest interior details; no line or detail thinner than 4 px. No gradients, no grain, no texture, no blur, no drop shadows, no glow, no glass effects, and no 3D depth.

Output hygiene: one scene only; no people, no additional nodes, no text, no letters, no numbers, no logos, no watermark, no background fill, no frame, and no border.
```

| Slot | File | Status |
|---|---|---|
| master | no-owner-sessions-route/master.png | Done |

## no-friend-connections-route — illustration

**Source:** `docs/Envoy/branding.md` → Asset Style Guide → Illustration Direction; `docs/Envoy/screens/04-friend-connections.md` → Declared Assets (Screen 4 empty state)

**Prompt:**
```text
A square flat-vector empty-state illustration showing that two personal agents can connect only after both owners consent, and pointing toward the invite action. On a transparent background, place the owner's personal agent node at lower left and a waiting friend-agent placeholder at upper right. Each node is a rounded geometric-organic pebble: the owner's node is filled lagoon blue #0891B2 with a bold deep teal #083344 outline and a small pale aqua #CFFAFE inner seed; the waiting placeholder is filled mist neutral #EEF3F1 with the same deep teal outline and an open bright cyan #67E8F9 inner seed.

A thick lagoon-blue #0891B2 flowing route ribbon arcs from the owner's node toward the upper right and ends just past centre in a solid rounded consent half-link with a small pale aqua #CFFAFE dot. Across a clean open gap, a matching consent half-link waits in mist neutral #EEF3F1 with a deep teal #083344 outline and an open lagoon-blue dot, attached by a short route segment to the waiting placeholder. The two smooth rounded half-links face each other without touching. From the open gap, a slimmer near-black green #14201F route curves down toward the lower right and ends in an outlined circle holding a bold lagoon-blue #0891B2 plus sign, leading the eye down to the invite action. Add only a few small bright cyan #67E8F9 and pale aqua #CFFAFE leaf, dot, and arc accents around the nodes and route.

Flat geometric-organic vector style with crisp solid fills, bold 16px deep teal outlines on the main nodes, half-links, and invite ring, a 20px main route ribbon, 10px half-weight secondary lines, and no detail thinner than 8px. Square 1:1 frame, 1200 × 1200 vector master with a centred composition and generous transparent margin, clear when scaled to 320px. No grain, texture, shadow, highlight, or gradient; no text, lettering, numbers, watermark, human figures, or background.
```

| Slot | File | Status |
|---|---|---|
| master | no-friend-connections-route/master.png | Done |

## no-confirmed-memory-route — illustration

**Source:** branding.md → Asset Style Guide → Illustration Direction; screens/07-memory.md → Declared Assets

**Prompt:**
```text
A square 1024x1024 flat vector illustration on a transparent background. One idea: a calm, open route waits for its first confirmed detail, with a clear path to starting an owner session. A bold flowing S-curved route ribbon sweeps diagonally from a large personal-agent node at lower left, through an open empty memory waypoint at center, to a smaller owner-session start node at upper right. The personal-agent node is a plump geometric-organic rounded form filled lagoon-500 #0891B2 with a bold lagoon-900 #083344 outline and a small lagoon-100 #CFFAFE core. The owner-session start node is a rounded square filled lagoon-700 #0E7490 with a bold lagoon-900 #083344 outline and a single centered neutral-100 #EEF3F1 right-pointing play triangle. The route is a bold lagoon-700 #0E7490 band with a lagoon-900 #083344 outline and a lagoon-300 #67E8F9 inner highlight. The confirmed-memory waypoint is an open, empty circular ring — complete, calm, and waiting — with a neutral-100 #EEF3F1 interior, a bold neutral-300 #B9C4BF outer ring, and a thin lagoon-500 #0891B2 inner rim. Two small geometric-organic accent pebbles in lagoon-100 #CFFAFE and lagoon-300 #67E8F9 sit beside the route to balance the composition. Style: flat geometric-organic vector in duotone lagoon and neutral tones, bold outline with medium forms and fine details scaled to the canvas; primary outlines are bold 20px at this size, secondary forms 12px, and no detail thinner than 4px. Clean flat fills with no gradients, no grain, no texture, and no drop shadows. Keep the composition centered with generous clear space so it reads clearly at empty-state sizes from 160px to 320px. No text, no letters, no numbers, no watermark, and no people.
```

| Slot | File | Status |
|---|---|---|
| master | no-confirmed-memory-route/master.png | Done |

## no-approval-requests-route — illustration

**Source:** docs/Envoy/branding.md → Asset Style Guide → Illustration Direction; docs/Envoy/screens/08-approvals.md → Declared Assets; docs/Envoy/screens.md → Shared Assets

**Prompt:**
```text
Flat geometric-organic vector illustration on a transparent background, square 1:1 canvas, 1024 × 1024 pixels, composed centrally with generous empty margin. Two rounded, pebble-like personal agent nodes sit at the lower left and upper right, each a smooth organic orb with one small solid dot companion, filled in pale aqua #CFFAFE and off-white #EEF3F1 with bold 12-pixel deep teal #083344 outlines. Between them runs one continuous, flowing cyan-teal #0891B2 route line in a smooth, relaxed curve. At the center of the route, the line passes cleanly through an open rounded archway gate made of two curved posts and a soft lintel, filled off-white #EEF3F1 with a bold deep teal #083344 outline, leaving the way completely open and unobstructed with nothing waiting at it. Beyond the gate the route continues and settles into a neat compact stack of three flat ledger tabs, ruled with soft grey-green #B9C4BF lines and outlined at half weight 6 pixels in deep teal #083344, with one small tapered arrowhead on the route pointing toward the ledger stack. Secondary forms use 6-pixel half-weight outlines; fine detail lines are no thinner than 3 pixels. Flat solid fills only, crisp vector edges, no gradients, no shadows, no texture, no background. No text, no letters, no numerals, no logos, no watermark, no people, one single illustration.
```

| Slot | File | Status |
|---|---|---|
| master | no-approval-requests-route/master.png | Done |

## no-action-log-route — illustration

**Source:** docs/Envoy/branding.md → Asset Style Guide → Illustration Direction; docs/Envoy/screens/09-action-log.md → Declared Assets; docs/Envoy/screens.md → Screen Inventory

**Prompt:**
```text
Draw a flat geometric-organic vector illustration on a centered 4:3 landscape artboard, 320 × 240 px, with even clear space around the artwork.

A single, larger rounded personal-agent node sits in the lower-left third as the clear starting point, its hollow center holding one small solid anchor dot. From it, one smooth, broad route unfurls and curves through the center into three smaller rounded agent nodes gathered in a loose arc on the right. A second, slimmer route branches gently between the two lower nodes so the network reads as flowing routes between personal agents. The far end of the main route stays visibly open toward the upper right, with two small unlabelled rounded stop markers resting along the path. All forms float freely with no ground plane.

Use flat, clean closed shapes with gently rounded, slightly organic silhouettes and medium-sized forms; keep the composition airy and centered. Give the starting node and main route a bold 8 px outline on the 320 px-wide canvas, use half that weight for the supporting nodes and slimmer route, and keep every fine detail at least 2 px wide at that size. Use crisp edges and solid fills only, with no texture, no shading, and no blur.

Limit the palette to teal and neutral tones: deep teal #0E7490 for the bold outlines and main route; brighter teal #0891B2 for the filled active node accents and anchor dot; pale aqua #CFFAFE for node interiors and route highlights; deep neutral #14201F for small secondary dots; and light neutral #EEF3F1 for neutral node fills. Leave the background fully transparent.

Render target: flat vector master, transparent background, no text, no letters, no numbers, no watermark, no people, no interface chrome, no drop shadows, no gradients.
```

| Slot | File | Status |
|---|---|---|
| master | no-action-log-route/master.png | Done |

## first-owner-sign-up-route — illustration

**Source:** docs/Envoy/branding.md → Asset Style Guide → Illustration Direction; docs/Envoy/screens/10-sign-up.md → Declared Assets; docs/Envoy/screens.md → Screen Inventory

**Prompt:**
```text
A horizontal welcome illustration for a mobile sign-up screen, 1600 × 1000 px master at 8:5 aspect ratio, flat geometric-organic vector style with bold outlines, medium-sized forms, and crisp detail scaled to the canvas. On the left, one calm adult owner figure rendered as a simplified geometric-organic bust with mature proportions and no facial detail, in pale neutral #EEF3F1 with deep neutral #14201F outline and muted neutral #68766F secondary shapes, holds an unlabelled open envelope with a check mark in one hand and an unlabelled document sheet with a circular seal and check mark in the other. Both checked items sit along a continuous rounded rule boundary drawn in deep lagoon #0E7490, showing the owner completes email verification and accepts the terms before the route advances. Inside that single boundary sits exactly one personal-agent node, drawn as a rounded capsule with a lagoons #0891B2 body, a light lagoon #67E8F9 core, and a deep teal #083344 outline. A single flowing route in deep lagoon #0E7490 with a light lagoon #67E8F9 inner highlight leaves the agent, passes through the two owner-held checkpoints, continues to an open account ring with a plus symbol in lagoon #0891B2 and pale lagoon #CFFAFE, then sweeps down toward the lower right and ends in a clear rounded directional arrowhead aimed at the primary action below; the entire route stays visibly inside the rule boundary, which arcs around the agent and checkpoints and narrows into a gateway beside the finished account ring. Use only solid flat fills from deep teal #083344, deep lagoon #0E7490, lagoon #0891B2, light lagoon #67E8F9, pale lagoon #CFFAFE, deep neutral #14201F, muted neutral #68766F, soft neutral #B9C4BF, and pale neutral #EEF3F1. At the 1600 × 1000 px master use a bold 8 px outer outline, 4 px inner linework, and no detail thinner than 3 px. Transparent background with clean alpha edges; flat vector output with solid fills, no gradients, no shadows, no glow, no texture, no text, no letters, no numbers, no labels, no watermarks, no logos, and no second scene.
```

| Slot | File | Status |
|---|---|---|
| master | first-owner-sign-up-route/master.png | Done |

## personal-agent-onboarding-route — illustration

**Source:** docs/Envoy/branding.md → Asset Style Guide → Illustration Direction; docs/Envoy/screens/11-onboarding.md → Declared Assets

**Prompt:**
```text
A flat geometric-organic vector illustration on a 1200 × 900 px, 4:3 landscape artboard, composed as one centered scene with generous transparent negative space. Left of center, the owner's personal agent is a rounded seed-like orb built from medium flat shapes: a teal body (#0891B2), a pale cyan face (#CFFAFE), a bold deep blue-teal outline (#083344), and a small inset circular identity badge containing a simple check mark in near-black green-gray (#14201F). Right of center, a second personal agent is an equal-sized rounded diamond form with a pale gray-green body (#EEF3F1), a bold deep blue-teal outline (#083344), a dark green-black core (#14201F), and one muted gray-green secondary line (#68766F), visibly distinct from the first agent. A single thick, smooth route with rounded joins flows from the left agent through the center and curves toward a small open pale-cyan waypoint (#67E8F9) at the lower right. At the center, two equal curved lobes—one teal (#0891B2) extending from the left agent and one darker teal (#0E7490) extending from the right agent—join at matching ends into one complete circular consent knot around the route, whose center stays open and unobstructed. Bold deep blue-teal outlines (#083344) define the two agents and the consent knot; secondary lines and interior details use half that stroke weight. Medium flat shapes dominate, and fine details stay at least 3 px at the 1200 × 900 master size. Use only these flat fills: deep blue-teal #083344, teal #0891B2, darker teal #0E7490, pale cyan #67E8F9, pale cyan tint #CFFAFE, near-black green-gray #14201F, muted gray-green #68766F, and pale gray-green #EEF3F1. Clean flat vector shapes on a transparent background, no gradients, no grain, no texture, no drop shadows, no text, no letters, no numerals, no watermark, no UI chrome, no people.
```

| Slot | File | Status |
|---|---|---|
| master | personal-agent-onboarding-route/master.png | Done |

## no-notifications-route — illustration

**Source:** branding.md → Asset Style Guide → Illustration Direction; screens/12-notifications.md → Declared Assets

**Prompt:**
```text
Flat geometric-organic vector illustration on a 4:3 landscape artboard, 1200 × 900 px, transparent background, centered with generous clear margins, made for a mobile empty state and legible when displayed 160–320 px wide. One calm, open route network ready for its first activity: three rounded personal-agent nodes cluster across the left and center as soft geometric pebble discs with simple dot-and-arc agent marks; broad ribbon-like routes flow smoothly between them in gentle S-curves, passing through empty circular waypoints and continuing as one open path toward a large rounded open gateway at the right whose opening faces forward. The paths feel live, quiet, and unfilled, leaving space for activity to arrive. Flat geometric-organic shapes with soft rounded corners; bold deep teal #083344 outline around the main nodes and primary route, with secondary forms and inner details at half that line weight. Duotone lagoon and neutral palette only: deep teal #083344 for outlines, route seams, and agent marks; mid lagoon teal #0891B2 for the primary route ribbon and two agent-node fills; light lagoon cyan #67E8F9 for the secondary ribbon and waypoint rings; pale lagoon tint #CFFAFE for soft inner node facets; cool neutral light #EEF3F1 for the largest neutral node and gateway face; soft neutral grey-green #B9C4BF for fine accent strokes and the smallest node fill. Solid flat fills, crisp clean edges, no gradients, no shadows, no texture, no grain. Nothing smaller than 2 px at 160 px display width. No text, no letters, no numerals, no labels, no logos, no watermark, no people, no extra objects.
```

| Slot | File | Status |
|---|---|---|
| master | no-notifications-route/master.png | Done |

## no-privacy-requests-route — illustration

**Source:** `docs/Envoy/branding.md` → Asset Style Guide → Illustration Direction; `docs/Envoy/screens/13-settings.md` → Declared Assets (Screen 13 Settings, `/settings`)

**Prompt:**
```text
Flat geometric-organic vector illustration on a 4:3 landscape canvas, 1200 x 900, transparent background, for a privacy-requests empty state. A single calm personal agent node sits left of centre: a rounded pebble-like capsule filled with pale aqua #CFFAFE and accented with bright teal #0891B2, enclosed by a bold deep-teal #083344 outline, with a small bright-teal #0891B2 core dot and a quiet pale-aqua #CFFAFE halo shape behind it. From this node, four smooth flowing ribbon-like routes curve outward to the right in an open fan. Three secondary routes are drawn at half the bold outline weight in cool grey #B9C4BF and end in small rounded endpoints holding simple geometric forms: an open rounded sheet, a rounded square crossed by one diagonal pencil stroke, and a rounded pebble with a clean hollow centre. The fourth, lowest route is the primary route, drawn at bold outline weight in bright teal #0891B2 with a deep-teal #083344 edge; it flows rightward and slightly downward, carrying a small rounded tray-with-outward-arrow badge, and ends in an open welcoming rounded arrowhead pointing toward clear empty space at the lower right. A few small pale-aqua #CFFAFE circular beads and soft mist #EEF3F1 pebble shapes sit along the routes as quiet secondary accents. Rounded joins and caps throughout, closed simple shapes, even flat fills, duotone teal-and-neutral palette, fine detail never thinner than 2 px at 1200 x 900, no shading, no gradients, no shadows, no texture, no text, no letters, no numbers, no human figures, no watermark, no background fill.
```

| Slot | File | Status |
|---|---|---|
| master | no-privacy-requests-route/master.png | Done |

## no-owner-profile-route — illustration

**Source:** docs/Envoy/branding.md → Asset Style Guide → Illustration Direction; docs/Envoy/screens/14-owner-profile.md → Declared Assets (Screen 14: Owner Profile, `/profile`); docs/Envoy/screens.md → Screen Inventory

**Prompt:**
```text
Create a square 1:1 flat vector empty-state illustration, 1200 × 1200 px, for an owner-profile screen with no saved detail yet, on a fully transparent background. A compact network of three abstract personal-agent nodes fills the center: one larger owner-agent node, a rounded deep-teal and pale-aqua disc with a small light inner core, and two smaller companion agent nodes placed upper left and lower right. Smooth flowing route ribbons connect the nodes and bend gently through the composition; along the upper-left route, a simple two-bar preference valve narrows and fans the ribbon, and along the lower-right route, a rounded boundary rail keeps the ribbon close to its calm curve. A third route leaves the owner node and sweeps into the upper-right focal point: a blank, empty rounded-rectangle availability field with a clean unfilled interior and no writing, where the route ends in a small open arrowhead pointing into the field. This is the only element that feels unfinished, making the next step visibly about filling availability while preferences and boundaries quietly shape coordination between the agent nodes.

Render flat geometric-organic shapes with smooth rounded joins and gentle flowing curves. Give the primary node, primary routes, and the pointing arrowhead a bold #083344 deep-teal outline; use half that outline weight for secondary nodes, inner folds, the preference valve, and the boundary rail; keep all fine detail at 2 px or larger at full 1200 px size. Use only flat solid fills: #083344 deep teal for primary outlines and deep structural accents; #0891B2 lagoon teal for the main route ribbons, the central node face, and the arrowhead; #CFFAFE pale aqua for soft route interiors, the central core halo, and a light tint inside the empty field; #EEF3F1 pale neutral mist for light node faces and the blank field surface; #B9C4BF soft neutral grey-green for the companion nodes, preference valve, and boundary rail; #14201F near-black green for a few sparse anchor dots. No gradients, no grain, no texture, no scan lines, and no drop shadows. Keep the network fully inside the frame with generous clear margin on every side. No text, letters, numbers, logos, watermarks, human figures, interface chrome, or background fill.
```

| Slot | File | Status |
|---|---|---|
| master | no-owner-profile-route/master.png | Done |

## no-payment-methods-route — illustration

**Source:** docs/Envoy/branding.md → Asset Style Guide → Illustration Direction; docs/Envoy/screens/15-payment-methods.md; docs/Envoy/screens.md

**Prompt:**
```text
A square 1:1 flat vector illustration sized for a 1024×1024 canvas, composed with clear margins and readable at small empty-state sizes. One single centered scene: an open, empty payment-card form sits just right of center as a calm, unprinted rounded outline with a blank face and an open circular socket at its lower edge, its interior filled with pale neutral gray-green #EEF3F1 and edged in soft cool gray #B9C4BF. To the left, a little higher, sits one personal agent node: a rounded pebble-like lagoon shape filled with soft cyan #CFFAFE, outlined in deep teal #083344, with a single solid deep-teal #083344 core dot and a small muted slate #3F4A48 secondary dot. A bold flowing route ribbon in base lagoon #0891B2 leaves the agent node, curves smoothly across the middle of the canvas, and ends in a rounded terminal just short of the card's open socket, leaving a clear open gap that reads as ready to connect. A small purchase token, a simple rounded lozenge in bright lagoon #67E8F9 with a deep-teal #083344 outline, rides the route and is enclosed by one thin, calm spend-limit arc in muted slate #3F4A48, showing a bounded path from agent to card. Near the empty card's open socket, one small plus-shaped marker in base lagoon #0891B2 points toward the open connection point without touching it. Flat geometric-organic vector construction, bold deep-teal #083344 outlines on the card and agent node, half-weight outlines on the route arc, plus marker, and secondary details, medium rounded forms, fine details kept no smaller than 2px at output size, solid flat fills only, transparent background, no gradients, no drop shadows, no glow, no texture, no people, no letters, no numbers, no logos, no brand marks, no watermark, no second scene.
```

**Variants:** none declared

| Slot | File | Status |
|---|---|---|
| master | no-payment-methods-route/master.png | Done |

## no-safety-activity-route — illustration

**Source:** `docs/Envoy/branding.md` → Asset Style Guide → Illustration Direction; `docs/Envoy/screens/16-safety-help.md` → Screen 16: Safety & Help; `docs/Envoy/screens.md` → Screen Inventory

**Prompt:**
```text
Flat geometric-organic vector illustration in a square 1:1 frame, centered with even transparent margins. Subject: one continuous, unbroken safety route flows as a smooth, gently curving band between two rounded personal-agent nodes and ends at a third open, welcoming support node. The two agent nodes are clean circles with simple inner cores, placed at different heights so the route forms a calm S-curve; the support node is a softly squared rounded form with a shallow open arch inside. This is an empty-state illustration for a blocked-accounts list on a safety and help screen, acting as a calm visual lead-in to a separate contact-support action. Flat geometric-organic vector style with medium-scale forms and rounded caps and joins. Line: bold primary outline around the nodes and support form, half-weight line for the flowing route and secondary divisions, fine detail never thinner than 2 px and large enough to read at empty-state size. Color: dark lagoon teal #083344 for primary outlines; deep teal #0E7490 for the main route and support node; pale cyan #CFFAFE for agent-node fills and inner highlights; light neutral gray-green #B9C4BF for secondary shapes; soft off-white #EEF3F1 for quiet base forms; a small accent of bright lagoon cyan #0891B2. Clean flat fills with no grain, no texture, no shading, no gradients, and no glow. No people, no text, no letters, no numbers, no logos, no watermark. Transparent background; deliver as a scalable vector master.
```

**Variants:** none declared

| Slot | File | Status |
|---|---|---|
| master | no-safety-activity-route/master.png | Done |

## recover-access-route — illustration

**Source:** branding.md → Asset Style Guide → Illustration Direction; screens/17-recover-access.md → Declared Assets

**Prompt:**
```text
Flat geometric-organic vector illustration on a transparent background, square 1:1 canvas at 1024 × 1024, centered with comfortable transparent margin on all sides. One clear idea: recovery restores access to a personal agent. In the lower left, a single unlabelled sealed envelope with a simple folded flap begins one continuous bold flowing route that curves left to right across the canvas and reconnects an isolated rounded personal-agent node to a compact cluster of companion agent nodes on the upper right, with the route passing cleanly into the isolated node to show restored access. Agent nodes are rounded geometric organic forms with a simple inner core dot; a few quiet secondary route bands and short curved spurs sit behind the main path. Use solid flat fills only: deep teal #083344 for bold outer contours and the envelope outline, bright cyan-teal #0891B2 for the main route and primary node fills, light cyan #67E8F9 for secondary route bands and inner cores, near-white #EEF3F1 for large neutral node fills, soft gray-green #B9C4BF for secondary neutral forms, and charcoal gray-green #3F4A48 for small internal details. Bold outline on the envelope, isolated agent node, and main route; half-weight lines for companion nodes, folds, and connectors; fine details stay at least 2 px wide at this size. Crisp vector-ready edges, flat matte fills, no gradients, no glow, no shadows, no texture, no people, no lettering, labels, numbers, or watermark.
```

**Variants:** none declared

| Slot | File | Status |
|---|---|---|
| master | recover-access-route/master.png | Done |
