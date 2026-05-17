# DESIGN.md
## PROFESSIONAL FIELD OPERATIONS PLATFORM
### UI/UX DESIGN SYSTEM

Version: 2.0  
Platform: Flutter Mobile (Android & iOS)  
Theme: Professional Minimalism  
Target Users:
- Project Managers
- Supervisors
- Site Engineers
- Field Workers
- Operations Teams
- Enterprise Clients

---

# 1. DESIGN PHILOSOPHY

This application is built for operational professionals.

The UI must communicate:
- reliability
- clarity
- control
- professionalism

Avoid:
- flashy startup aesthetics
- neon gradients
- cyberpunk colors
- playful gaming UI
- futuristic AI branding

This is not an AI toy.

This is operational software used in real working environments:
- construction sites
- maintenance operations
- field services
- enterprise coordination

Users must feel:
- focused
- efficient
- organized

not:
- overstimulated by glowing purple buttons designed by someone who discovered Figma yesterday.

---

# 2. CORE DESIGN PRINCIPLES

## 2.1 Minimal Cognitive Load

The interface must reduce mental effort.

Users should instantly understand:
- where they are
- what needs attention
- what action to take

Avoid:
- clutter
- decorative elements
- excessive charts
- noisy layouts

---

## 2.2 Functional Over Decorative

Every UI element must serve a purpose.

No meaningless animations.
No decorative gradients.
No floating glassmorphism experiments.

---

## 2.3 Professional Enterprise Feel

The application should feel:
- stable
- mature
- trustworthy

Similar emotional tone:
- Linear
- Jira
- Notion
- Slack
- GitHub
- Monday.com Enterprise

But more mobile-friendly and operational-focused.

---

## 2.4 Speed & Accessibility

Primary actions must be:
- easy to reach
- fast to execute
- readable outdoors
- usable one-handed

---

# 3. COLOR SYSTEM

# IMPORTANT

DO NOT USE:
- neon purple
- bright cyan
- glowing gradients
- AI-style dark themes
- excessive saturation

This application targets professionals, not crypto conference attendees.

---

# 3.1 LIGHT MODE

## Background
- Primary: #F8FAFC
- Secondary: #FFFFFF
- Tertiary: #F1F5F9

---

## Text Colors
- Primary Text: #0F172A
- Secondary Text: #475569
- Muted Text: #94A3B8

---

## Primary Brand Color
### Deep Navy
- #1E293B

Purpose:
- navigation
- primary headers
- selected states

---

## Accent Color
### Muted Amber
- #D4A373

Purpose:
- primary CTA
- highlights
- active indicators

Professional alternative to aggressive startup yellow.

---

## Success
- #166534

## Warning
- #B45309

## Error
- #B91C1C

## Info
- #1D4ED8

---

# 3.2 DARK MODE

## Background
- Primary: #0F172A
- Secondary: #111827
- Surface: #1E293B

---

## Text Colors
- Primary: #F8FAFC
- Secondary: #CBD5E1
- Muted: #64748B

---

## Accent
### Soft Gold
- #C6A969

---

## Border
- #334155

---

# 4. TYPOGRAPHY

# Primary Font

## Inter

Reasons:
- professional
- highly readable
- modern enterprise feel
- excellent mobile rendering

Alternative:
- SF Pro Display

DYNAMIC TYPOGRAPHY & LAYOUT SCALING

- Dynamic Type Support: The design system must support OS-level text size preferences (iOS/Android). Senior field workers often set their device fonts to maximum. The UI must not clip or break when text scales up.
- Card & Button Constraints: Never hardcode the height of a button or card. Rely on dynamic padding so elements can expand safely if the text wraps to a second line.

---

# Typography Scale

## Display
- 32
- SemiBold

## H1
- 28
- SemiBold

## H2
- 22
- SemiBold

## H3
- 18
- Medium

## Body
- 15-16
- Regular

## Label
- 13
- Medium

## Caption
- 12
- Regular

---

# 5. SPACING SYSTEM

Base Unit: 8px

Spacing:
- 4
- 8
- 12
- 16
- 24
- 32
- 40

UI must feel breathable.

Avoid:
- crowded cards
- tight padding
- compressed layouts

Professional apps need visual calmness.

---

# 6. ICONOGRAPHY

Style:
- outline icons
- minimal
- clean geometry

Recommended:
- Lucide
- Material Symbols Rounded

Avoid:
- cartoon icons
- colorful icons
- oversized illustrations

---

# 7. COMPONENT DESIGN

# 7.1 BUTTONS

## Primary Button

Style:
- solid navy
- white text
- subtle radius

Radius:
- 14px

States:
- hover
- pressed
- disabled

No glow effects.

---

## Secondary Button

Style:
- outlined
- neutral background

Purpose:
- secondary actions
- less important workflows

---

## Danger Button

Style:
- muted red
- subtle emphasis

Avoid bright aggressive red.

---

# 7.2 CARDS

Card Radius:
- 18px

Card Style:
- soft elevation
- subtle borders
- minimal shadows

Avoid:
- floating neon shadows
- over-layered glass effects

---

# 7.3 INPUT FIELDS

Requirements:
- large touch target
- clear focus state
- readable labels

Input Style:
- flat
- soft border
- subtle active outline

---

# 8. NAVIGATION DESIGN

# Bottom Navigation

Items:
- Home
- Tasks
- Projects
- Activity
- Profile

Center FAB:
- Quick Report

---

# Navigation Style

Minimal.
No floating futuristic effects.

Professional apps should feel stable.

Not like spaceship dashboards from random AI startups.

---

# 9. SCREEN DESIGN

# 9.1 DASHBOARD

Purpose:
Provide operational overview.

Sections:
- Active Projects
- Pending Tasks
- Team Activity
- Operational Alerts
- Recent Evidence Uploads

Layout:
- vertically structured
- easy scanning

---

# 9.2 TASK SCREEN

Must prioritize:
- clarity
- evidence
- status
- deadlines

Hierarchy:
1. Status
2. Task Name
3. Assigned Team
4. Timeline
5. Attachments
6. Activity Log

---

# 9.3 PROJECT SCREEN

Display:
- progress percentage
- gantt overview
- active workers
- recent updates
- operational cost

Avoid:
- analytics overload

---

# 9.4 ACTIVITY TIMELINE

Core Feature.

Contains:
- location history
- uploaded evidence
- task updates
- voice notes
- check-ins

UI:
- vertical timeline
- compact cards
- quick scanning

---

# 9.5 CAMERA EVIDENCE SCREEN

Must be:
- ultra fast
- distraction free

Primary Actions:
- capture
- annotate
- submit

Auto Watermark:
- timestamp
- location
- project
- worker name

---

# 10. UX PRINCIPLES

# 10.1 Fast Actions

Users must complete critical workflows quickly.

Examples:
- upload evidence < 10 sec
- create task < 20 sec
- approve expense < 5 sec

---

# 10.2 Offline UX

System must gracefully handle:
- unstable network
- no signal
- delayed sync

UI should clearly display:
- synced
- pending sync
- failed upload

Without alarming users unnecessarily.

---

# 10.3 Operational Transparency

The interface should encourage:
- accountability
- documentation
- traceability

This is why:
- activity timeline
- location tracking
- evidence uploads

are core UX components.

---

# 11. DARK MODE STRATEGY

Dark mode should feel:
- elegant
- neutral
- low-fatigue

Avoid:
- pure black
- neon highlights
- colorful glows

Dark mode is for usability.
Not for pretending the app is powered by quantum AI consciousness.

---

# 12. MICROINTERACTIONS

Allowed:
- subtle fade
- soft scale
- smooth transitions
- tactile feedback

Duration:
150ms - 250ms

Avoid:
- bounce animations
- exaggerated transitions
- distracting motion

HAPTIC FEEDBACK

Field Context:
Workers often wear heavy gloves, operate in loud environments (construction sites/factories), or struggle with screen glare under direct sunlight.

    Core Rule: Do not rely solely on visual or auditory cues. Use device haptic feedback to confirm critical actions.

    Usage Patterns:

        Light Haptic: Navigation changes, pull-to-refresh, toggling switches.

        Medium Haptic: Successful primary actions (e.g., report submitted, evidence saved).

        Heavy / Double Haptic: Critical warnings or errors (e.g., connection lost during upload, invalid data entry).
        

# 13. DATA VISUALIZATION

Charts must be:
- minimal
- readable
- practical

Recommended:
- line charts
- progress bars
- timeline indicators

Avoid:
- rainbow dashboards
- unnecessary 3D charts
- decorative infographics

---

# 14. ENTERPRISE FEEL

The app should feel:
- dependable
- expensive
- operationally serious

Users should think:
"This system helps me control operations."

Not:
"This looks like an NFT trading platform."

---

# 15. ACCESSIBILITY

Requirements:
- high contrast
- outdoor readability
- large touch targets
- colorblind-safe indicators

Do not rely only on color for status.

Always pair:
- icon
- label
- color

---

# 16. DESIGN ANTI-PATTERNS

NEVER USE:
- neon purple gradients
- glowing cyan borders
- animated backgrounds
- glassmorphism overload
- excessive blur
- oversized illustrations
- playful onboarding mascots

This is enterprise operational software.

Not an AI-generated landing page trying to impress investors who think "synergy" is a measurable KPI.

---

# 17. FINAL USER EXPERIENCE GOAL

The user experience should feel:

- calm
- reliable
- structured
- efficient
- trustworthy

# 18. OPERATIONAL UI/UX OPTIMIZATION

This application is not a casual productivity app.

This is a realtime operational coordination platform operating under:
- unstable network conditions
- field mobility
- background synchronization
- realtime reconciliation
- high-frequency state updates
- multitasking workflows

The UI/UX system must optimize:
- operational speed
- cognitive clarity
- low-latency perception
- field reliability
- realtime readability
- high-density interaction

---

# 18.1 REALTIME UX PRINCIPLES

Realtime systems must feel:
- responsive
- stable
- trustworthy

Even under:
- websocket reconnects
- offline replay
- delayed synchronization
- network degradation

The user must NEVER feel:
- confused
- uncertain
- desynchronized

---

# 18.2 OFFLINE-FIRST UX RULES

Offline behavior must be visible but non-alarming.

Users should clearly understand:
- what is synced
- what is pending
- what failed
- what is replaying

WITHOUT:
- aggressive warnings
- scary dialogs
- technical terminology

Preferred indicators:
- subtle status chips
- muted icons
- inline synchronization states

Avoid:
- blocking popups
- fullscreen offline errors
- excessive retry prompts

---

# 18.3 PERCEIVED PERFORMANCE UX

Perceived speed is critical.

Even when:
- replay queue active
- websocket reconnecting
- uploads pending
- map hydrating
- gantt recalculating

UI must feel:
- responsive
- fluid
- operational

Implementation guidance:
- optimistic rendering
- progressive hydration
- skeleton loading
- incremental rendering
- lazy widget construction
- virtualized lists
- deferred heavy calculations

Avoid:
- UI freezes
- blocking loaders
- sudden layout shifts
- full-screen spinners

---

# 19. KANBAN BOARD UX OPTIMIZATION

# Goals

Kanban must feel:
- fast
- tactile
- operationally dense
- scalable

Even with:
- hundreds of tasks
- realtime updates
- offline mutations

---

# 19.1 DRAG & DROP UX

Requirements:
- smooth drag physics
- low-latency feedback
- immediate optimistic movement
- subtle haptic feedback

Card movement must:
- animate quickly
- avoid exaggerated transitions
- preserve context visibility

Avoid:
- slow easing
- long animations
- oversized drag previews

---

# 19.2 REALTIME UPDATE HANDLING

Realtime task movement must:
- avoid visual jumping
- avoid board reflow chaos
- preserve scroll position

Incoming realtime updates should:
- animate subtly
- preserve user focus
- avoid interrupting active gestures

---

# 19.3 LARGE BOARD SCALABILITY

Support:
- large task volume
- multiple columns
- high-frequency updates

Requirements:
- virtualized task rendering
- lazy column hydration
- pagination where necessary
- render isolation per column

Avoid:
- rebuilding entire board
- nested scroll lag
- frame drops during drag

---

# 20. GANTT CHART UX OPTIMIZATION

# Core Problem

Gantt charts become unusable on mobile when:
- overloaded
- too zoomed out
- horizontally chaotic

This system must prioritize:
- operational readability
- touch precision
- timeline clarity

---

# 20.1 MOBILE GANTT STRATEGY

Requirements:
- pinch zoom
- adaptive timeline density
- sticky task labels
- horizontal scroll inertia
- smooth drag handles

Task bars must remain:
- readable
- selectable
- touch-friendly

---

# 20.2 TIMELINE VISUALIZATION

Use:
- subtle grid lines
- muted dependency lines
- clear progress indicators

Avoid:
- excessive chart decoration
- rainbow task colors
- overloaded timeline visuals

---

# 20.3 REALTIME GANTT UPDATES

Realtime changes must:
- animate minimally
- preserve viewport
- avoid timeline jumps

Conflict/replay states should display:
- subtle pending indicators
- lightweight sync states

---

# 21. MAP & GEOLOCATION UX

Maps are operational tools.

NOT decorative dashboard elements.

---

# 21.1 MAP PERFORMANCE

Requirements:
- marker clustering
- viewport-based rendering
- lazy marker hydration
- movement interpolation
- reduced redraw frequency

Avoid:
- rendering all markers simultaneously
- unnecessary animations
- map repaint storms

---

# 21.2 FIELD VISIBILITY

Map readability outdoors is critical.

Requirements:
- high contrast markers
- large touch targets
- clear worker differentiation
- readable movement trails

Avoid:
- tiny markers
- low-contrast overlays
- overloaded legend systems

---

# 21.3 GPS UX

Users must clearly understand:
- active tracking
- degraded GPS quality
- offline location buffering
- reconnect synchronization

Use:
- subtle GPS quality indicators
- lightweight status chips
- muted operational alerts

---

# 22. TASK LIST UX OPTIMIZATION

Task lists are the operational backbone.

They must optimize:
- scanning speed
- action speed
- information density

---

# 22.1 TASK CARD HIERARCHY

Priority order:
1. Status
2. Task Name
3. Deadline
4. Assigned User
5. Sync State
6. Attachments
7. Activity Indicators

Avoid:
- oversized cards
- excessive whitespace
- decorative metadata

---

# 22.2 QUICK ACTIONS

Support:
- swipe actions
- inline completion
- fast reassignment
- quick upload access
- quick evidence capture

Primary operational workflows should require:
- minimal taps
- minimal navigation depth

---

# 23. VOICE CALL UX

Voice calls are operational communication tools.

NOT social-media communication interfaces.

---

# 23.1 CALL SCREEN

Prioritize:
- connection clarity
- participant visibility
- low-latency perception
- reconnection transparency

Display:
- signal quality
- reconnect state
- mute state
- active speaker

Avoid:
- decorative call screens
- oversized avatars
- entertainment-style layouts

---

# 23.2 BACKGROUND CALL UX

When minimized:
- persistent floating controls
- quick mute access
- reconnect indicators
- low-distraction overlays

---

# 24. VIDEO CALL UX

# Core Goal

Maintain communication clarity under unstable mobile networks.

---

# 24.1 ADAPTIVE LAYOUTS

Support:
- grid layout
- active speaker mode
- compact participant mode
- low-bandwidth mode

Requirements:
- responsive landscape handling
- tablet optimization
- reconnect-safe UI states

---

# 24.2 LOW BANDWIDTH UX

When network degrades:
- reduce visual complexity
- prioritize audio continuity
- gracefully downgrade video quality

Users must understand:
- degraded quality
- reconnect attempts
- participant connectivity

WITHOUT panic-inducing alerts.

---

# 25. EXPENSE TRACKING UX

Financial workflows must feel:
- trustworthy
- clear
- auditable

---

# 25.1 RECEIPT UX

Requirements:
- fast capture
- preview before upload
- upload progress visibility
- retry transparency

Avoid:
- confusing attachment flows
- hidden upload failures

---

# 25.2 APPROVAL FLOW UX

Users must instantly understand:
- pending approvals
- rejected expenses
- approved state
- replay state

Use:
- status chips
- timeline audit entries
- lightweight approval history

---

# 26. GLOBAL PERFORMANCE UX

# Core Rule

Never allow realtime systems to visually overwhelm the user.

---

# 26.1 LOADING STATES

Use:
- skeleton loaders
- progressive hydration
- partial rendering

Avoid:
- fullscreen loading blockers
- repeated loading flashes
- layout jumping

---

# 26.2 ERROR STATES

Operational software must fail gracefully.

Errors should:
- remain calm
- remain actionable
- avoid technical jargon

Preferred tone:
- informative
- operational
- solution-oriented

Avoid:
- panic dialogs
- stack traces
- aggressive warnings

---

# 26.3 RECONNECT UX

Realtime reconnect behavior must feel:
- stable
- predictable
- controlled

Users should see:
- subtle reconnect indicators
- pending sync visibility
- replay progress only when relevant

Avoid:
- excessive reconnect notifications
- flashing banners
- noisy sync animations

---

# 27. TABLET & LANDSCAPE UX

This platform will often be used:
- in vehicles
- in field offices
- on tablets
- in landscape orientation

Requirements:
- responsive panel layouts
- adaptive navigation rails
- split-view optimization
- persistent operational side panels

---

# 28. FINAL OPERATIONAL EXPERIENCE GOAL

The system should feel:

- calm under pressure
- operationally reliable
- fast under unstable networks
- readable under outdoor conditions
- trustworthy during synchronization
- efficient during multitasking

The user should feel:
"I can manage operations confidently."

NOT:
"I am fighting a realtime distributed system disguised as a mobile app."