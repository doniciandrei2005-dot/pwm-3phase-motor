# 3-phase motor-control PWM: spec, plan, repo layout

Version 0.2 (draft for discussion), 10 December 2026

> Assumptions: 100 MHz system clock, single clock domain, synchronous active-low reset (`rst_n`). No board yet, so the focus is design and verification. The board stage is replaced by an out-of-context Vivado synthesis run (resource and Fmax numbers) until a board is available. Changing the clock later only affects the frequency formulas and the constraints file.

---

## 1. Specification

### 1.1 Features

| # | Feature | Details |
|---|---------|---------|
| F1 | 3 complementary channels | `pwm_h_o[2:0]`, `pwm_l_o[2:0]` (phases A, B, C), one shared timebase |
| F2 | 16-bit timebase | 8-bit prescaler, 16-bit period |
| F3 | Edge-aligned | Counter 0 → PERIOD, then wraps to 0. `f_pwm = f_clk / ((PRESC+1) · (PERIOD+1))` |
| F4 | Center-aligned | Counter 0 → PERIOD → 0 (up/down). `f_pwm = f_clk / ((PRESC+1) · 2 · PERIOD)` |
| F5 | Per-phase duty | 16-bit `CMP_x`. Reference signal: `ref_x = (cnt < CMP_x)`. `CMP_x = 0` means 0%, `CMP_x > PERIOD` means 100% |
| F6 | Shadow registers | PERIOD and CMP_x are written to a shadow register and only take effect at the update event (cnt = 0), so there are no glitches mid-period. Can be disabled in CTRL |
| F7 | Dead-time | 8-bit `DEADTIME`, in `clk` cycles (not prescaled). The output turning on is delayed by DT cycles; the output turning off drops immediately. A pulse shorter than DT disappears completely |
| F8 | Polarity | Each of the 6 outputs can be inverted (motor drivers often have an active-low low-side input) |
| F9 | Fault | `fault_i` with configurable polarity, synchronized with 2 FFs. All outputs go to the inactive state within **3 clk cycles** of the fault edge. The fault is latched: outputs stay off until software clears the flag (W1C) **and** the input is no longer active |
| F10 | Interrupts | Level `irq_o` = OR of the STATUS flags masked by IRQ_EN (period event, fault) |
| F11 | APB interface | APB3 (PREADY, PSLVERR), 32-bit data, 8-bit address. No wait states. PSLVERR = 1 on an unmapped address |

Inactive output state = logic 0 **after** polarity is applied (the pin is at the level that turns the transistor off). Spell this out in the README; it is a classic interview question.

### 1.2 Register map (offset from base, 32-bit registers)

| Offset | Name | Access | Reset | Fields |
|--------|------|--------|-------|--------|
| 0x00 | CTRL | RW | 0x0000_0000 | [0] EN, [1] MODE (0 = edge, 1 = center), [2] SHADOW_EN, [3] FAULT_POL (0 = fault active high), [6:4] OUT_EN for phases A/B/C |
| 0x04 | PRESC | RW | 0x0000_0000 | [7:0] PRESC |
| 0x08 | PERIOD | RW | 0x0000_FFFF | [15:0] PERIOD (written to shadow if SHADOW_EN = 1) |
| 0x0C | CMP_A | RW | 0x0000_0000 | [15:0] CMP |
| 0x10 | CMP_B | RW | 0x0000_0000 | [15:0] CMP |
| 0x14 | CMP_C | RW | 0x0000_0000 | [15:0] CMP |
| 0x18 | DEADTIME | RW | 0x0000_0000 | [7:0] DT in clk cycles |
| 0x1C | OUTPOL | RW | 0x0000_0000 | [5:0] invert for {L_C, L_B, L_A, H_C, H_B, H_A} |
| 0x20 | STATUS | W1C / RO | 0x0000_0000 | [0] PERIOD_EVT (W1C), [1] FAULT (W1C, cannot be cleared while the fault is active), [8] FAULT_RAW (RO), [9] RUNNING (RO) |
| 0x24 | IRQ_EN | RW | 0x0000_0000 | [0] PERIOD_IE, [1] FAULT_IE |
| 0x28 | CNT | RO | 0x0000_0000 | [15:0] current counter value |
| 0x2C | ID | RO | 0x5057_0100 | "PW" + version 1.0 |

General rules: unused bits read as 0. Writes to RO registers are ignored (no PSLVERR). These are exactly what the RAL model and the built-in tests (`uvm_reg_hw_reset_seq`, `uvm_reg_bit_bash_seq`) check, and the W1C and RO fields will give you interesting RAL work.

### 1.3 Top-level interface (`pwm_top`)

| Signal | Dir | Width | Description |
|--------|-----|-------|-------------|
| `clk` | in | 1 | system clock (100 MHz assumed) |
| `rst_n` | in | 1 | synchronous active-low reset |
| `psel`, `penable`, `pwrite` | in | 1 | APB control |
| `paddr` | in | 8 | address (word aligned) |
| `pwdata` | in | 32 | write data |
| `prdata` | out | 32 | read data |
| `pready` | out | 1 | always 1 (no wait states) |
| `pslverr` | out | 1 | error on unmapped address |
| `fault_i` | in | 1 | fault input, asynchronous |
| `pwm_h_o` | out | 3 | high side A/B/C |
| `pwm_l_o` | out | 3 | low side A/B/C |
| `irq_o` | out | 1 | interrupt |

### 1.4 Block diagram

![Block diagram](img/block_diagram.png)

Source: [img/block_diagram.svg](img/block_diagram.svg). Copy both into `docs/img/` in your repo. Redraw it in draw.io if you want to edit it as the design evolves.

Design note: register the final outputs so the pins never see combinational glitches. Count that register in the 3-cycle fault budget (2 sync FFs + 1 output register).

---

## 2. Staged plan

Estimates assume about 8 hours a week alongside university. Total: **~14 weeks**, so starting now you finish around mid-March 2027, before the application period. Each stage ends with a deliverable you send me for review.

| Stage | What you do | Deliverable / definition of done | Estimate |
|-------|-------------|----------------------------------|----------|
| 0. Setup | Create the repo, copy the spec into `docs/`, write a script that compiles and runs an empty TB in XSim (`xvlog`, `xelab`, `xsim`) | `make sim TEST=smoke` (or `python run.py`) works from the command line | 0.5 wk |
| 1. Core RTL | `pwm_timebase`, `pwm_compare`, `pwm_deadtime`, `pwm_fault`, `pwm_output` + a simple directed TB, no UVM, just to look at waveforms | Correct waveforms in both modes; you explain why, I review | 2 wk |
| 2. APB integration | Adapt your CID2 APB slave, write `pwm_regs` (shadow, W1C, RO), build `pwm_top` | Read ID = 0x5057_0100 and write/read every register from a directed TB | 1 wk |
| 3. UVM skeleton | `apb_if`, APB agent (seq_item, driver, monitor, sequencer, agent), env, base_test, smoke test | A test that does some APB writes/reads and you see them in the monitor log | 2 wk |
| 4. Reference model + scoreboard | `pwm_if`, a passive monitor on the outputs that measures period, high/low time and actual dead-time; a reference model that predicts those values from the configuration; a scoreboard that compares | A test that configures the PWM and gets PASS from the scoreboard over hundreds of periods | 2 wk |
| 5. RAL + random sequences | Hand-written RAL model (to learn it), adapter + predictor, `uvm_reg_hw_reset_seq`, `uvm_reg_bit_bash_seq`, constrained-random configuration sequences | Built-in RAL tests pass; 4-6 random tests with meaningful constraints | 1.5 wk |
| 6. SVA | Assertions: H and L never active together; dead-time ≥ DT; fault → outputs inactive in ≤ 3 cycles; outputs stable while EN = 0; APB protocol. Attached with `bind`, not inside the RTL | All assertions pass in regression; for each one you have shown it fires when you break the RTL on purpose | 1 wk |
| 7. Coverage + regression | Covergroups: mode × prescaler × boundary periods × duty (0, 100%, extremes) × DT (0, small, > pulse); fault in different phases; register access. Regression script with N seeds, report with `xcrg` | `make regress` runs everything, HTML coverage report, functional coverage ≥ 95% with a justification for the rest | 1.5 wk |
| 8. Implementation | No board yet: out-of-context Vivado synthesis and implementation with a 100 MHz clock constraint, resource and timing reports. Later, with a board: `fpga_top` with something that writes the registers (simple: an FSM doing APB writes from switches; bonus: a UART → APB bridge), `.xdc`, LEDs or a small motor driver | LUT/FF usage and Fmax from the reports; with a board, a short video/photos plus measurements | 1 wk (+1 wk with a board) |
| 9. Documentation and CV | README, block diagram, register map, verification plan, coverage report, bug log | Clean public repo + 3-4 CV bullets with numbers | 1 wk |

Two habits from stage 0 that make a difference in interviews:

1. **`docs/bug_log.md`**: write down every bug the TB finds (which test, which component caught it, root cause). At the end you get "X bugs found by verification", the best CV number for a verification role.
2. **Small commits with clear messages.** Whoever opens your repo also looks at the history.

CV numbers you will have at the end: number of tests, number of seeds in regression, functional and code coverage (%), number of assertions, bugs found, FPGA resources (LUT/FF) and maximum frequency from the timing report.

Tool note: XSim supports UVM 1.2, covergroups, SVA and code coverage (`xelab -cc_type sbct`, report with `xcrg`). If you hit an XSim limitation (some SVA constructs or complex constraints), run the same piece on EDA Playground as a cross-check and note it in the README. A regression that runs on two simulators is a plus.

---

## 3. Repo layout

```
pwm-3phase-motor/
├── README.md                  # summary, diagram, numbers, how to run
├── LICENSE
├── .gitignore                 # xsim.dir/, *.wdb, *.jou, *.log, *.pb, out/
├── Makefile                   # make sim TEST=..., make regress, make cov, make synth
├── docs/
│   ├── spec.md                # this document, maintained by you
│   ├── register_map.md        # or generated from a source file
│   ├── verification_plan.md   # feature → test / assertion / coverpoint
│   ├── bug_log.md
│   ├── img/                   # block diagram, waveforms, board photos
│   └── coverage/              # exported xcrg report (final version only)
├── rtl/
│   ├── pwm_pkg.sv             # parameters, register addresses
│   ├── apb_slave.sv           # reused from CID2
│   ├── pwm_regs.sv
│   ├── pwm_timebase.sv
│   ├── pwm_compare.sv
│   ├── pwm_deadtime.sv
│   ├── pwm_fault.sv
│   ├── pwm_output.sv
│   └── pwm_top.sv
├── tb/
│   ├── directed/              # simple TBs from stages 1-2
│   ├── interfaces/
│   │   ├── apb_if.sv
│   │   └── pwm_if.sv
│   ├── uvm/
│   │   ├── apb_agent/         # pkg, seq_item, driver, monitor, sequencer, agent, cfg
│   │   ├── pwm_agent/         # pkg, passive monitor, transaction
│   │   ├── ral/               # pwm_reg_block, adapter
│   │   ├── env/               # env, env_cfg, ref_model, scoreboard, coverage
│   │   ├── seq/               # config, random and fault sequences
│   │   ├── tests/             # base_test + tests
│   │   └── tb_top.sv
│   └── sva/
│       ├── pwm_sva.sv
│       ├── apb_sva.sv
│       └── pwm_bind.sv
├── sim/
│   ├── files_rtl.f            # RTL filelist
│   ├── files_tb.f             # TB filelist
│   ├── tests.list             # tests + seed count for regression
│   └── run.py                 # or tcl/sh scripts called from the Makefile
├── syn/
│   ├── syn.xdc                # 100 MHz clock constraint for out-of-context runs
│   └── synth.tcl              # Vivado non-project mode: synth, impl, reports
├── fpga/                      # later, once you have a board
│   └── <board>/               # fpga_top.sv, <board>.xdc, build.tcl
└── .github/workflows/
    └── lint.yml               # optional: Verilator --lint-only on the RTL (Vivado can't run in CI)
```

Simulation outputs go to `out/` (git-ignored) so the repo stays clean.

---

## 4. Your first step

1. Tell me whether your CID2 APB slave is APB3 or APB4 (does it have `PSTRB`/`PPROT`?).
2. Read the spec and challenge any decision you don't like (for example the center-aligned formula or what CMP > PERIOD means). In an interview you must be able to defend every choice, so it's better if they are yours.
3. Do stage 0, then write `pwm_timebase.sv` (prescaler + counter, both modes, `upd_evt` output) and send it to me for review with a waveform screenshot.

Hints for the timebase, no code: think about what happens when PERIOD changes while the counter is already above the new value (that's why shadow registers exist), how you detect the peak and the valley in center-aligned mode without losing a cycle, and what the counter does while EN = 0.
