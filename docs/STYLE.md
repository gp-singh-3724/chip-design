# Writing guide for these docs (for authors)

Audience: a motivated self-learner in India with no electronics or Verilog
background, who intends to become a professional chip designer. Assume they
can program a little in Python. Assume nothing about hardware.

Every document must:
- Start with a 3-5 line "What you will learn" and "Prerequisites" block.
- Explain WHY before HOW. Motivate every concept with the problem it solves.
- Use worked examples with every step shown. Never skip algebra.
- Use ASCII diagrams for circuits, waveforms, and block diagrams.
- Give Verilog snippets where relevant, complete and compilable with Icarus
  Verilog (iverilog). Use Verilog-2001/SystemVerilog syntax that iverilog
  accepts with -g2012.
- Call out common mistakes in a "Pitfalls" section.
- End with graded exercises (easy, medium, hard) and a "Where this shows up
  in a real chip" paragraph connecting the topic to industry practice.
- Use plain English. Define every acronym on first use. No em-dashes.
- Be long. Depth over brevity. 400 to 900 lines per document is expected.
- Use Markdown headings, tables, and fenced code blocks.
- Do not reference anything outside these docs by relative path except
  other docs in this docs/ tree and the lessons/ tree.
