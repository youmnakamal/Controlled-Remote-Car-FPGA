# Controlled Remote Car (FPGA, VHDL)

A two-wheel car that you drive with a wireless handheld remote, controlled entirely by an FPGA. It is our project for Digital System Design (CSEN 605) at the German University in Cairo, idea I from the course project list. The design is written in VHDL and runs on a Terasic DE10-Lite board (Intel MAX 10). There is no microcontroller in the car, so every output is decided by the FPGA.

## What the car does

The remote sends five driving commands: forward (F), backward (B), left (L), right (R) and stop (S). It also has ON, OFF, Police ON and Police OFF buttons. The car never picks a direction by itself. It carries out your command, but only after checking that direction against four IR obstacle sensors (front, back, left, right).

When something is in the way of the selected direction, the car stops, a warning LED turns on, a warning beep plays and the command letter blinks on the 7-segment display. Only that direction is blocked, so you can still drive away from the obstacle. When the obstacle is removed, the car carries on with the stored command.

Police Mode alternates red and blue lights and plays a two-tone siren. It never overrides obstacle blocking. If the car is blocked while the siren is on, the warning beep replaces the siren and the lights keep flashing.

The priority of the conditions, from highest to lowest, is:

1. System OFF: motors stop, lights and sound off, display shows OFF.
2. Obstacle in the selected direction: motors stop, warning LED and beep, letter blinks.
3. Police Mode: lights and siren, movement is not affected.
4. Normal movement.

The display shows the command (F, b, L, r, S) on HEX0, and OFF or POL on the left displays. The board switches work as a kill switch (SW0), a way to power the car without the remote's ON button (SW1), and a backup for Police Mode (SW2). KEY0 resets everything.

## How the design works

All 12 VHDL files are in `src/`, written in VHDL-93. We followed four rules: one 50 MHz clock for everything (slow events use one-cycle enable pulses, never divided clocks), a synchronous active-low reset, every external input goes through a 2-flip-flop synchroniser and a filter, and every output is registered. Timing values and pin numbers are constants in `car_pkg.vhd` and are passed to the modules as generics, so the testbenches can run with small values.

The signal flow is:

1. `rf_decoder` reads the remote's 4-bit code and the valid line from the HT12D decoder. It only accepts a code after it has been stable for 20 ms, and turns it into events.
2. `command_latch` stores the selected command. If an unknown code arrives, or two different directions arrive within 100 ms, it stores S.
3. `safety_ctrl` is the control state machine. It has 8 states (OFF, STOP, FWD, BWD, LEFT, RIGHT, PAUSE, BLOCKED) and checks the priority rules on every clock cycle. Changing from one moving direction to another goes through a 100 ms pause to protect the gearbox and the motor driver. Police Mode is not an input of this state machine, which is why it cannot override blocking.
4. `motor_map` turns the allowed movement into the four L298N inputs with PWM speed control (250 Hz, 100 steps). A motor's forward and backward pins are never on together.
5. `police_lights`, `sound_gen` and `seg7_driver` drive the lights, the buzzer and the displays.

`car_lights.vhd` is an optional extra module for headlights, a brake light and blinkers. It is not part of the required behaviour.

## Hardware

- Terasic DE10-Lite (MAX 10, 10M50DAF484C7G), powered over USB
- 433 MHz RF receiver with an HT12D decoder on the car, and an HT12E encoder with a transmitter on the remote
- 4 KY-032 IR obstacle sensors
- L298N motor driver, two DC gear motors, 2WD chassis, 18650 battery pack (7.4 V) for the motors
- Passive buzzer, red and blue LEDs and a yellow warning LED, switched through 2N2222 transistors

The FPGA and the motors have separate supplies with a shared ground, so motor current spikes can't reset the FPGA. All FPGA pins run at 3.3 V, so the 5 V outputs of the receiver go through 10 kΩ and 20 kΩ voltage dividers. The full wiring tables and the pin assignment are in the report (sections 4 and 5), and the pins are set in `quartus/top_level.qsf`.

## Simulation

There are 13 self-checking testbenches in `sim/`, one per module plus a full-system one. Each prints `ALL CHECKS PASSED` or lists what failed. The full-system testbench (`tb_top_level`) walks through 19 steps: reset, ON and OFF, all five commands, the direction-change pause, blocking in front with a safe direction still allowed, Police Mode with and without an obstacle, conflicting inputs, and the board switches.

To run them in ModelSim, choose File, then Change Directory, and select the `sim` folder. Then run:

```
do compile_all.do
do run_all_tests.do
do wave_top.do
```

The last one opens the full-system run with grouped waveforms.

![Outputs when F is blocked](docs/images/waveform-outputs-blocked.png)

Motor patterns for forward, backward, left and stop. When the front is blocked the motors go to 0000, the warning LED turns on, the buzzer beeps and the letter blinks.

![Police Mode with an obstacle](docs/images/waveform-police-outputs.png)

Police Mode with the red and blue lights alternating. When F is pressed into the obstacle, the warning beep replaces the siren.

![ModelSim transcript](docs/images/modelsim-all-checks-passed.png)

## Building and programming

Open `quartus/top_level.qpf` in Quartus (the project was made with 18.1), compile it, and program the DE10-Lite with the Programmer. The pin assignments, device and 50 MHz timing constraint are already in the `.qsf` and `.sdc` files.

## Testing on the real car

We first checked the IN1 to IN4 patterns with test LEDs before connecting the motors, then tested all commands on the floor, obstacle blocking in all four directions, Police Mode, and OFF while driving. Everything passed. The report lists the problems we hit and how we solved them, for example:

- The wheels turned in the wrong directions because of wiring through the breadboard. We wired the L298N straight to the header.
- The remote lost commands when the buzzer sounded. We added capacitors, a diode across the buzzer and moved the antenna away from the buzzer wires.
- The car drifted because the left motor was stronger. We added PWM speed control and tuned a left-wheel trim to 90 %.

## Files

```
src/       12 VHDL design files
sim/       13 testbenches and ModelSim scripts
quartus/   project file, pin assignments, timing constraint
docs/      project report (PDF) and simulation screenshots
```

The full project report is in `docs/Project_Report.pdf`.
