# ResQ AI: IRJMETS Manuscript Preparation & Formatting Guide

## 1. Overview & Template Compliance Notice
This guide establishes the precise formatting, typographic, structural, and editorial guidelines mandated by the **International Research Journal of Modernization in Engineering Technology and Science (IRJMETS)** for academic paper submission. 

Authors preparing an academic manuscript based on the ResQ AI documentation package must adhere strictly to these template requirements. Deviations in font face, point size, line spacing, margins, or abstract word limits frequently result in immediate desk rejection by the editorial board.

> **Important Template Notice:** The original IRJMETS Microsoft Word template (`.docx`) specifies exact page layouts, headers, footers, and two-column formatting. If the `.docx` template file is stored outside this repository, authors must open the template in Microsoft Word and populate the ResQ AI manuscript content directly into the pre-configured Word template styles.

---

## 2. Typographic Specifications & Style Rules

| Paper Element | Font Family | Font Style | Size (pt) | Alignment | Line Spacing | Special Constraints |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Paper Title** | Cambria | **Bold** | 14 pt | Centered | Single (1.0) | Title Case, no abbreviations, no ending period |
| **Author Names** | Cambria | **Bold** | 12 pt | Centered | Single (1.0) | Comma-separated with superscript affiliation numbers |
| **Author Affiliations** | Cambria | Regular (Italic)| 11 pt | Centered | Single (1.0) | Department, Institution, City, State, Country |
| **Section Headings (Level 1)**| Cambria | **Bold** | 12 pt | Left / Justified | Single (1.0) | Numbered in Roman Numerals (e.g., **I. INTRODUCTION**) |
| **Subheadings (Level 2)** | Cambria | **Bold** | 11 pt | Left | Single (1.0) | Lettered (e.g., *A. Problem Formulation*) |
| **Abstract Heading** | Times New Roman| **Bold** | 10 pt | Justified | Single (1.0) | Header labeled: **ABSTRACT** |
| **Abstract Body Text** | Times New Roman| Regular | 10 pt | Justified | Single (1.0) | **STRICT MAXIMUM: 200 Words in ONE single paragraph** |
| **Keywords Heading** | Cambria | **Bold** | 10 pt | Left | Single (1.0) | Header labeled: **Keywords:** |
| **Keywords Text** | Cambria | Regular | 10 pt | Left | Single (1.0) | Exactly 4 to 6 comma-separated keywords |
| **Main Body Paragraphs** | Times New Roman| Regular | 10 pt | Justified | Single (1.0) | Two-column format (unless single-column required) |
| **Table Captions** | Times New Roman| **Bold** | 9 pt | Centered | Single (1.0) | Above table (e.g., **Table 1: Dependency Matrix**) |
| **Figure Captions** | Times New Roman| Regular | 9 pt | Centered | Single (1.0) | Below figure (e.g., *Figure 1: System Architecture*) |
| **References Text** | Times New Roman| Regular | 9 pt | Justified | Single (1.0) | IEEE bracket style (e.g., `[1]`, `[2]`), hanging indent |

---

## 3. Mandatory Manuscript Structure

The research paper must be structured across the following nine standardized academic sections:

### Section 1: Title, Authors & Affiliations
* Concise, impactful title: e.g., *ResQ AI: A Resilient Edge-to-Cloud Mobile Architecture for Voice-Assisted Triage and Offline-First Disaster Coordination*.
* Full author names and institutional affiliations as cataloged in `AUTHOR_INFORMATION.md`.

### Section 2: Abstract (Strict 200-Word Constraint)
* **Rule:** Must be written as a **single, unified paragraph** containing **no more than 200 words**.
* **Essential Elements:**
  1. Problem statement (telephony congestion, shock-induced panic, network failure during disasters).
  2. Proposed system (ResQ AI, multimodal voice triage, offline Write-Ahead Log).
  3. Key architectural mechanisms (local-first Hive persistence, 20-second heartbeat probe, tri-role dispatch topology, zero client SMS permissions).
  4. Empirical results (69 passed Flutter tests, 28 passed backend tests, zero duplicate dispatches).
  5. Concluding significance.

### Section 3: Keywords
* 4 to 6 targeted technical keywords:  
  *Keywords: Crisis Informatics, Disaster Management Systems, Offline-First Mobile Architecture, Voice SOS, Natural Language Processing, Tri-Role Emergency Dispatch.*

### Section 4: I. INTRODUCTION
* Background on crisis response and the "Golden Hour" in trauma mitigation.
* Limitations of centralized Public Safety Answering Points (PSAPs) and legacy telephony switchboards.
* High cognitive load during acute distress; failure of multi-field mobile data forms.
* Network fragility and cellular base-station collapse at disaster epicenters.
* Summary of ResQ AI objectives and organizational structure of the paper.

### Section 5: II. METHODOLOGY & SYSTEM ARCHITECTURE
* Overall system topology (Mobile client, transport layer, Node.js backend, dispatch targets).
* Reference **Figure 1** (*ResQ AI System Architecture*).
* Multimodal Voice SOS intake: acoustic streaming via `speech_to_text`, human-in-the-loop review gate, and cloud NLP triage.
* Reference **Figure 3** (*Voice SOS and AI Triage Pipeline*).
* Offline-first resilience: embedded Hive Write-Ahead Log (`offline_queue_v1`), client-minted idempotency tokens (`clientIncidentId`), and 20-second reachability probe.
* Reference **Figure 4** (*Offline WAL Queue and Synchronization Lifecycle*).

### Section 6: III. MODELING AND ANALYSIS
* Formal end-to-end emergency lifecycle and finite state machine transitions.
* Reference **Figure 2** (*End-to-End Emergency Sequence Diagram*).
* Tri-role routing matrix: Fire & Rescue (`AGY-FIRE-TIPTUR`), Medical Services (`AGY-EMS-TIPTUR`), and Ordinary Responders.
* Operational justification for the complete exclusion of unvetted "Volunteer" roles.
* Mathematical formulation of rate limiting and duplicate elimination ledger algorithms.
* Security analysis: elimination of `SEND_SMS` permissions and Google Play Protect compliance.

### Section 7: IV. RESULTS AND DISCUSSION
* Static code analysis findings (`flutter analyze`: 0 issues found across 60+ files).
* Automated Flutter test results: 10/10 offline synchronization tests passed, 69 aggregate unit/widget tests passed.
* Backend test results: 20/20 dispatch architecture tests passed, 8/8 telephony gateway tests passed.
* Native Android build verification: Universal FAT release APK (65.05 MB) and App Bundle (62.67 MB) installed cleanly on Android 14 (API 34) hardware without security warnings.
* Comparative evaluation against legacy mobile emergency systems (Table).
* Critical discussion of system limitations (lack of ad-hoc BLE mesh, acoustic degradation in > 85 dB noise, single-node SQLite write locking).

### Section 8: V. CONCLUSION & FUTURE WORK
* Summary of verified engineering contributions.
* Restatement of the feasibility of zero-SMS permission emergency dispatch.
* Proposed future research: opportunistic delay-tolerant BLE mesh networking, quantized on-device TinyML inference, and multi-language Indian vernacular support.

### Section 9: ACKNOWLEDGMENTS & REFERENCES
* Acknowledgments to departmental faculty guides and project advisors.
* 11 verified academic references formatted in strict IEEE numerical citation style `[1]–[11]` as cataloged in `REFERENCES_AND_RELATED_WORK.md`.

---

## 4. Preservation of Template Geometry & Formatting Rules

When copying manuscript text into Microsoft Word:
1. **Page Margins:** Maintain standard IRJMETS margins: Top: 0.75" (19.05 mm), Bottom: 0.75" (19.05 mm), Left: 0.75" (19.05 mm), Right: 0.75" (19.05 mm).
2. **Column Formatting:** Two balanced columns (width: 3.35", spacing: 0.3") starting immediately after the Author Affiliations and Keywords block.
3. **Headers & Footers:** Do **not** overwrite the template's predefined journal header banner (*International Research Journal of Modernization in Engineering Technology and Science, Volume: XX, Issue: XX*) or page numbering fields.
4. **Tables:** Use horizontal borders only (top border, bottom border, and header separation border). Avoid vertical gridlines. All tables must be numbered consecutively and referenced in the body text.
5. **Figures:** All four figures must be inserted at high resolution (300 DPI+ or vector SVG converted to high-res PNG/EMF), centered across either a single column or spanned across two columns for wide diagrams (such as Figure 1 and Figure 2). Every figure must have a descriptive caption below it.
