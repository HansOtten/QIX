; LADDER for the KIM-1 with a 6850 ACIA and a VT100 compatible terminal
;
; 6502 version of the classic CP/M game Ladder by Yahoo Software (not
; Yahoo!), made after the Turbo Pascal reimplementation at
; https://github.com/mecparts/Ladder and its Free Pascal version.
;
;  1-JAN-2027: KIM-1 version, for Hans Otten, retro.hansotten.nl
;
; This program is free software; you can redistribute it and/or modify
; it under the terms of the GNU General Public License as published by
; the Free Software Foundation; either version 2 of the License, or
; (at your option) any later version.
;
; This program is distributed in the hope that it will be useful,
; but WITHOUT ANY WARRANTY; without even the implied warranty of
; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
; GNU General Public License for more details.
;
; RAM     : 8K, $2000-$3FFF, and page zero from $10
; Start   : $2000, from the KIM-1 monitor
; Terminal: 24 x 80, VT100, 9600 baud advised
;
; The serial port has to be an ACIA, at $1620 (KIM-1 Simulator, Corsham KIM
; Clone). The bit banged TTY port of the KIM-1 is not fit for this game: it
; cannot receive a key reliably while the program sends or calculates.
;
; Assemble: ptasm -65 -m LADACIA.ASM LADACIA.PAP
;
;----------------------------------------------------------------------
; Equates
;----------------------------------------------------------------------
;
ESC     .EQU    $1B
BEL     .EQU    $07
SI      .EQU    $0F
;
ROWS    .EQU    20              ; size of a level
COLS    .EQU    79
MAXACT  .EQU    9               ; the Lad and at most 8 rocks
NEWLAD  .EQU    100             ; an extra Lad for this score
BONUST  .EQU    3000            ; bonus time goes down every 3 seconds
;
; What the Lad or a rock does, or has to do. Also key codes.
;
PENDNG  .EQU    0               ; rock waits in the dispenser
NONE    .EQU    1
STOPPD  .EQU    2
UP      .EQU    3
UPRGHT  .EQU    4
RIGHT   .EQU    5
DNRGHT  .EQU    6
DOWN    .EQU    7
DNLEFT  .EQU    8
LEFT    .EQU    9
UPLEFT  .EQU    10
FALLNG  .EQU    11
JUMP    .EQU    12              ; from the keyboard
JMPRGT  .EQU    13
JMPUP   .EQU    14
JMPLFT  .EQU    15
JMPEND  .EQU    16
;
KNONE   .EQU    0               ; key codes: no key
KESC    .EQU    $80             ; the ESC key itself
KCTRLC  .EQU    $81
;
; Page zero
;
; The actors: number 0 is the Lad, 1 and up are the rocks
;
AX      .EQU    $10             ; column
AY      .EQU    $19             ; row
AD      .EQU    $22             ; what it does
AR      .EQU    $2B             ; what it has to do
AJ      .EQU    $34             ; step of a jump
AC      .EQU    $3D             ; character
;
SX      .EQU    $46             ; what is on the screen: column, row and
SY      .EQU    $4F             ; character, 0 is nothing
SC      .EQU    $58
;
NROCK   .EQU    $61             ; number of rocks
LEVEL   .EQU    $62             ; 1 to 7
SHOWNL  .EQU    $63             ; level number on the screen
CYCLE   .EQU    $64
LADS    .EQU    $65
SCORE   .EQU    $66             ; 2 bytes, hundreds
NEXTL   .EQU    $68             ; 2 bytes, score for the next Lad
BONUS   .EQU    $6A
INITB   .EQU    $6B             ; bonus time of this level
PEND    .EQU    $6C             ; are there waiting rocks?
NDISP   .EQU    $6D             ; number of dispensers
SPEED   .EQU    $6E             ; 0 to 4
BTICK   .EQU    $6F             ; 2 bytes, milliseconds
SEED    .EQU    $71             ; 2 bytes
HIGH    .EQU    $73             ; 2 bytes
LAST    .EQU    $75             ; 2 bytes, $FFFF is none
SOUND   .EQU    $77
ACT     .EQU    $78             ; actor we are busy with
XSAV    .EQU    $79
PTR     .EQU    $7A             ; 2 bytes
NX      .EQU    $7C
NY      .EQU    $7D
EVENT   .EQU    $7E             ; 1 the Lad dies, 2 level done
CNT     .EQU    $7F
;
; Page zero of the output and the I/O section
;
ROW     .EQU    $80
COL     .EQU    $81
CHR     .EQU    $82
CURR    .EQU    $83             ; cursor of the terminal, row 0: unknown
CURC    .EQU    $84
SAVX    .EQU    $85
SAVY    .EQU    $86
OUTN    .EQU    $87             ; characters in OBUF
RXIN    .EQU    $89             ; ring buffer with keys
RXOUT   .EQU    $8A
KSTATE  .EQU    $8B             ; cursor key sequence
RAWCH   .EQU    $94
ESCT    .EQU    $95             ; time since ESC
;
PROD    .EQU    $97             ; 2 bytes
MSG     .EQU    $99             ; 2 bytes
LDZERO  .EQU    $9B
TMP     .EQU    $9C
OLDX    .EQU    $9D
OLDY    .EQU    $9E
DISPX   .EQU    $9F             ; dispensers, 4 at most
DISPY   .EQU    $A3
STARTX  .EQU    $A7             ; where the Lad starts
STARTY  .EQU    $A8
ZPEND   .EQU    $A9
;
; RAM after the program. PRGEND has to be below the first one.
;
OBUF    .EQU    $3800           ; output buffer, 1 page
RBUF    .EQU    $3900           ; key buffer, 16
FIELD   .EQU    $3910           ; 22 rows of 80, rows 0 and 21 are solid
;
        .ORG    $2000
;
        JMP     START
;
;----------------------------------------------------------------------
; I/O section: 6850 ACIA
;
; For another system replace this section. The game uses only:
;
;  IOINIT  prepare the terminal line
;  IOEXIT  leave the program
;  IOSEND  send the OUTN characters in OBUF, set OUTN to 0
;  IOTIME  start the timer, A = time in units of 1.024 millisecond
;  IOWAIT  wait until this time has passed, receive keys
;          (always called soon after IOSEND)
;
; IOSEND and IOWAIT store received characters in RBUF, index RXIN,
; a ring of 16. All may change A, IOSEND has to keep X and Y.
;----------------------------------------------------------------------
;
TIMER   .EQU    $1747           ; 6530 timer, divide by 1024
MONTTY  .EQU    $1C4F           ; entry of the KIM-1 monitor
;
;
;----------------------------------------------------------------------
; 6850 ACIA, polled, no interrupts
;
; Change the address and the control byte here for another system.
;
; For a 6551: data is the first register and status the second, the bits
; are $08 received and $10 ready to send, and IOINIT is different.
;----------------------------------------------------------------------
;
ACIAS   .EQU    $1620           ; status and control
ACIAD   .EQU    ACIAS+1         ; data
ACIARS  .EQU    $03             ; control: master reset
ACIACT  .EQU    $15             ; control: 8 bits, no parity, 1 stop bit,
                                ; clock / 16, RTS low, no interrupts
RECFUL  .EQU    $01             ; status: character received
SNDRDY  .EQU    $02             ; status: ready to send
;
IOSEND  STX     SAVX
        STY     SAVY
        LDX     #0
IOSND1  CPX     OUTN
        BEQ     IOSND3
IOSND2  JSR     IOPOLL
        LDA     ACIAS
        AND     #SNDRDY
        BEQ     IOSND2
        LDA     OBUF,X
        STA     ACIAD
        INX
        BNE     IOSND1
IOSND3  LDA     #0
        STA     OUTN
        LDX     SAVX
        LDY     SAVY
        RTS
;
IOTIME  STA     TIMER
        RTS
;
IOWAIT  JSR     IOPOLL
        BIT     TIMER
        BPL     IOWAIT
        RTS
;
; Store a received character, if there is one. Changes A and Y.
; Also called during the calculations, so no key is missed.
;
IOPOLL  LDA     ACIAS
        AND     #RECFUL
        BEQ     IOPOL1
        LDY     RXIN
        LDA     ACIAD
        STA     RBUF,Y
        INY
        TYA
        AND     #15
        STA     RXIN
IOPOL1  RTS
;
IOINIT  LDA     #ACIARS
        STA     ACIAS
        LDA     #ACIACT
        STA     ACIAS
        LDA     #0
        STA     RXIN
        STA     RXOUT
        RTS
;
IOEXIT  JMP     MONTTY
;
;
;----------------------------------------------------------------------
; End of the I/O section
;----------------------------------------------------------------------
;
; Next key as a code, KNONE if there is none
;
GETKEY  LDX     RXOUT
        CPX     RXIN
        BEQ     GETKYN
        LDA     RBUF,X
        INX
        PHA
        TXA
        AND     #15
        STA     RXOUT
        PLA
        AND     #$7F
        STA     RAWCH
        LDX     KSTATE
        BEQ     GETKY1
        DEX
        BEQ     GETKY3          ; after ESC
        LDX     #0              ; after ESC [
        STX     KSTATE
        LDX     #3
GETKY2  CMP     ARROWS,X
        BEQ     GETKYD
        DEX
        BPL     GETKY2
        BMI     GETKYO
GETKY3  CMP     #'['
        BEQ     GETKY4
        CMP     #'O'
        BEQ     GETKY4
        STX     KSTATE          ; X is 0
GETKY1  CMP     #ESC
        BNE     GETKY5
        LDA     #1
        STA     KSTATE
        LDA     #0
        STA     ESCT
        BEQ     GETKEY
GETKY4  LDA     #2
        STA     KSTATE
        BNE     GETKEY
GETKY5  CMP     #3
        BEQ     GETKYC
        LDX     #8
GETKY6  CMP     KEYS,X
        BEQ     GETKYD
        DEX
        BPL     GETKY6
GETKYO  LDA     #STOPPD         ; all other keys
        RTS
GETKYD  LDA     KEYACT,X
        RTS
GETKYC  LDA     #KCTRLC
        RTS
GETKYN  LDA     KSTATE          ; an ESC with nothing after it?
        CMP     #1
        BNE     GETKYX
        INC     ESCT
        LDA     ESCT
        CMP     #3
        BCC     GETKYX
        LDA     #0
        STA     KSTATE
        LDA     #KESC
        RTS
GETKYX  LDA     #KNONE
        RTS
;
ARROWS  .TEXT   "ADCB"          ; ESC [ A: up, left, right, down
KEYS    .TEXT   "8462"          ; up, left, right, down
        .BYTE   $05,$13,$04,$18 ; control E S D X
        .BYTE   " "
KEYACT  .BYTE   UP,LEFT,RIGHT,DOWN,UP,LEFT,RIGHT,DOWN,JUMP
;
; Wait for a key, A = its code
;
WAITKY  JSR     FLUSH
WAITK1  LDA     #5
        JSR     IOTIME
        JSR     IOWAIT
        INC     SEED            ; random: depends on how long it takes
        BNE     WAITK2
        INC     SEED+1
WAITK2  JSR     GETKEY
        CMP     #KNONE
        BEQ     WAITK1
        RTS
;
; Send all and wait A units of 1.024 millisecond
;
DELAY   PHA
        JSR     FLUSH
        PLA
        JSR     IOTIME
        JMP     IOWAIT
;
; The same, one second
;
SECOND  LDA     #4
        STA     CNT
SECON1  LDA     #244
        JSR     DELAY
        DEC     CNT
        BNE     SECON1
        RTS
;
FLKEYS  LDA     RXIN            ; forget the keys
        STA     RXOUT
        LDA     #0
        STA     KSTATE
        RTS
;
;----------------------------------------------------------------------
; Output
;----------------------------------------------------------------------
;
PUTB    LDY     OUTN            ; A to the output buffer
        STA     OBUF,Y
        INC     OUTN
        RTS
;
FLUSH   LDA     #0              ; send all, cursor position unknown
        STA     CURR
        JMP     IOSEND
;
; Character A at ROW, COL. Keeps X.
;
DRAWCH  STA     CHR
        LDA     OUTN
        CMP     #216            ; keep room for PARK and CLRSCR
        BCC     DRAWC1
        TXA
        PHA
        JSR     PARK
        JSR     FLUSH
        PLA
        TAX
DRAWC1  LDA     ROW
        CMP     CURR
        BNE     DRAWC2
        LDA     COL
        CMP     CURC
        BEQ     DRAWC3
DRAWC2  LDA     #ESC
        JSR     PUTB
        LDA     #'['
        JSR     PUTB
        LDA     ROW
        JSR     PUTDEC
        LDA     #$3B            ; semicolon
        JSR     PUTB
        LDA     COL
        JSR     PUTDEC
        LDA     #'H'
        JSR     PUTB
DRAWC3  LDA     CHR
        JSR     PUTB
        LDA     ROW
        STA     CURR
        LDY     COL             ; column 80 is not used
        INY
        STY     CURC
        RTS
;
PUTDEC  LDY     #$30            ; A, 1 to 99
PUTDE1  CMP     #10
        BCC     PUTDE2
        SBC     #10
        INY
        BNE     PUTDE1
PUTDE2  PHA
        CPY     #$30
        BEQ     PUTDE3
        TYA
        JSR     PUTB
PUTDE3  PLA
        ORA     #$30
        JMP     PUTB
;
; Number A, or PROD, in 5 positions at ROW, COL
;
PRBYTE  STA     PROD
        LDA     #0
        STA     PROD+1
PRNUM   LDA     #0
        STA     LDZERO
        LDX     #4
PRNUM1  LDY     #$30
PRNUM2  LDA     PROD
        SEC
        SBC     TENL,X
        PHA
        LDA     PROD+1
        SBC     TENH,X
        BCC     PRNUM3
        STA     PROD+1
        PLA
        STA     PROD
        INY
        BNE     PRNUM2
PRNUM3  PLA
        TYA
        CMP     #$30
        BNE     PRNUM4
        CPX     #0
        BEQ     PRNUM4
        LDY     LDZERO
        BNE     PRNUM5
        LDA     #$20
        BNE     PRNUM5
PRNUM4  INC     LDZERO
PRNUM5  JSR     DRAWCH
        INC     COL
        DEX
        BPL     PRNUM1
        RTS
;
TENL    .BYTE   1,10,100,1000&$FF,10000&$FF
TENH    .BYTE   0,0,0,1000/256,10000/256
;
; Text at X (low), A (high): row, column, text, 0 and again. Row 0: end.
; $80 + n in a text skips n positions.
;
PRMSG   STX     MSG
        STA     MSG+1
PRMSG1  JSR     PRNEXT
        BEQ     PRMSG4
        STA     ROW
        JSR     PRNEXT
        STA     COL
PRMSG2  JSR     PRNEXT
        BEQ     PRMSG1
        BMI     PRMSG3
        JSR     DRAWCH
        INC     COL
        BNE     PRMSG2
PRMSG3  AND     #$7F
        CLC
        ADC     COL
        STA     COL
        BNE     PRMSG2
PRMSG4  RTS
;
PRNEXT  LDY     #0              ; next byte of MSG, keeps X
        LDA     (MSG),Y
        INC     MSG
        BNE     PRNEX1
        INC     MSG+1
PRNEX1  CMP     #0
        RTS
;
CLRSCR  LDX     #0
CLRSC1  LDA     TCLEAR,X
        BEQ     CLRSC2
        JSR     PUTB
        INX
        BNE     CLRSC1
CLRSC2  STA     CURR
        RTS
;
; Cursor to a free place on the last line, out of the field
;
PARK    LDX     #TPARK-TCLEAR
        BNE     CLRSC1
;
TCLEAR  .BYTE   ESC,"(B",SI,ESC,"[2J",0
TPARK   .BYTE   ESC,"[24;1H","  ",8,8,0
TRESET  .BYTE   ESC,"[r",ESC,"[2J",ESC,"[H",0
;
BEEP    LDA     SOUND
        BEQ     BEEP1
        LDA     #BEL
        JMP     PUTB
BEEP1   RTS
;
;----------------------------------------------------------------------
; Random number 0 to A-1, in A. A is small. Keeps X.
;----------------------------------------------------------------------
;
RAND    STA     TMP
        LDY     #8
RAND1   LSR     SEED+1
        ROR     SEED
        BCC     RAND2
        LDA     SEED+1
        EOR     #$B4
        STA     SEED+1
RAND2   DEY
        BNE     RAND1
        LDA     #0              ; SEED * A / 256, Y is 0
RAND3   CLC
        ADC     SEED
        BCC     RAND4
        INY
RAND4   DEC     TMP
        BNE     RAND3
        TYA
        RTS
;
;----------------------------------------------------------------------
; The playfield
;----------------------------------------------------------------------
;
; A = cell in row A, column Y. STA (PTR),Y changes it. Keeps X and Y.
;
CELL    STX     XSAV
        TAX
        LDA     ROWL,X
        STA     PTR
        LDA     ROWH,X
        STA     PTR+1
        LDX     XSAV
        LDA     (PTR),Y
        RTS
;
; The cell where actor X is, and the one below and above it
;
HERE    LDY     AX,X
        LDA     AY,X
        JMP     CELL
BELOW   LDY     AX,X
        LDA     AY,X
        CLC
        ADC     #1
        BNE     CELL
ABOVE   LDY     AX,X
        LDA     AY,X
        SEC
        SBC     #1
        JMP     CELL
;
; Is actor X on something solid? Zero flag set: yes
;
ONSOL   JSR     BELOW
        CMP     #'='
        BEQ     ONSOL1
        CMP     #'-'
        BEQ     ONSOL1
        CMP     #'H'
        BEQ     ONSOL1
        CMP     #'|'
        BEQ     ONSOL1
        JSR     HERE
        CMP     #'H'
ONSOL1  RTS
;
; Is there room for actor X in column A? Carry set: yes
;
EMPTY   TAY
        BEQ     EMPTY1          ; outside the field
        CPY     #COLS+1
        BCS     EMPTY1
        LDA     AY,X
        JSR     CELL
        CMP     #'|'
        BEQ     EMPTY2
        CMP     #'='
        BEQ     EMPTY2
EMPTY1  SEC
        RTS
EMPTY2  CLC
        RTS
;
; Unpack level LEVEL. Row by row:
;  0        : the rest of the row is free
;  $01-$1F n: n times the character that follows
;  $20-$7E  : a character
;  $80-$BF  : 1 to 64 spaces
;  $C0-$FF  : 1 to 64 times =
;
LOADMP  LDX     LEVEL
        LDA     LEVL-1,X
        STA     MSG
        LDA     LEVH-1,X
        STA     MSG+1
        JSR     PRNEXT
        STA     INITB
        JSR     PRNEXT
        STA     NROCK
        LDA     #0
        STA     NDISP
        STA     ROW
LOADM1  LDX     #$20            ; empty, rows 0 and 21 solid
        LDA     ROW
        BEQ     LOADM2
        CMP     #ROWS+1
        BNE     LOADM3
LOADM2  LDX     #'='
LOADM3  LDY     #0
        JSR     CELL
        TXA
        LDY     #COLS
LOADM4  STA     (PTR),Y
        DEY
        BPL     LOADM4
        INC     ROW
        LDA     ROW
        CMP     #ROWS+2
        BNE     LOADM1
;
        LDA     #1
        STA     ROW
LOADM5  LDA     #1
        STA     COL
LOADM6  JSR     PRNEXT
        BEQ     LOADM9
        BMI     LOADM7
        LDX     #1
        CMP     #$20
        BCS     LOADM8
        TAX
        JSR     PRNEXT
        JMP     LOADM8
LOADM7  PHA
        AND     #$3F
        TAX
        INX
        PLA
        CMP     #$C0
        LDA     #'='
        BCS     LOADM8
        LDA     #$20
LOADM8  STA     CHR
        JSR     PUTCEL
        INC     COL
        LDA     CHR
        DEX
        BNE     LOADM8
        LDA     COL
        CMP     #COLS+1
        BNE     LOADM6
LOADM9  INC     ROW
        LDA     ROW
        CMP     #ROWS+1
        BNE     LOADM5
        RTS
;
; CHR at ROW, COL in the field. The Lad and dispensers are special.
; Keeps X.
;
PUTCEL  LDA     CHR
        CMP     #'p'
        BNE     PUTCE1
        LDA     COL
        STA     STARTX
        LDA     ROW
        STA     STARTY
        RTS
PUTCE1  CMP     #'V'
        BNE     PUTCE2
        LDY     NDISP
        LDA     COL
        STA     DISPX,Y
        LDA     ROW
        STA     DISPY,Y
        INC     NDISP
PUTCE2  LDY     COL
        LDA     ROW
        JSR     CELL
        LDA     CHR
        STA     (PTR),Y
        RTS
;
;----------------------------------------------------------------------
; The Lad and the rocks
;----------------------------------------------------------------------
;
; Put rock X in a dispenser
;
NEWRCK  LDA     NDISP
        CMP     #2
        BCC     NEWRC1          ; only one
        JSR     RAND
        CLC                     ; number NDISP - 1 - A
        EOR     #$FF
        ADC     NDISP
        TAY
        BPL     NEWRC2
NEWRC1  LDY     #0
NEWRC2  LDA     DISPX,Y
        STA     AX,X
        LDA     DISPY,Y
        STA     AY,X
        LDA     #'o'
        STA     AC,X
        LDA     #PENDNG
        STA     AD,X
        STA     AJ,X
        LDA     #NONE
        STA     AR,X
        STA     PEND            ; not 0
        RTS
;
; Actor X is going to do what is asked. Asked to jump during a jump: stop
; first, the next step starts the new jump.
;
UPDDIR  LDA     AR,X
        CMP     #JUMP
        BNE     UPDDI1
        LDA     #STOPPD
        STA     AD,X
        RTS
UPDDI1  STA     AD,X
        LDA     #NONE
        STA     AR,X
        RTS
;
; Move actor X one step. Keeps X.
;
MOVACT
        JSR     IOPOLL          ; do not miss a key
        CPX     #0
        BNE     MOVRCK
        JMP     MOVREQ
;
; Only for rocks: they roll left or right, fall, or go down a ladder
;
MOVRCK  LDA     AD,X
        BNE     MOVRC1          ; not waiting
        LDA     AR,X
        CMP     #NONE
        BNE     MOVRC6
        RTS
MOVRC1  CMP     #STOPPD
        BNE     MOVRC6
        LDA     #2              ; on the floor: choose a direction
        JSR     RAND
        LSR     A
        BCS     MOVRC2
        LDA     AX,X            ; left if possible
        CMP     #2
        BCC     MOVRC3
        SBC     #1
        JSR     EMPTY
        BCS     MOVRC4
        BCC     MOVRC3
MOVRC2  LDA     AX,X            ; right if possible
        CMP     #COLS
        BCS     MOVRC4
        ADC     #1
        JSR     EMPTY
        BCC     MOVRC4
MOVRC3  LDA     #RIGHT
        BNE     MOVRC5
MOVRC4  LDA     #LEFT
MOVRC5  STA     AR,X
;
MOVRC6  LDA     AX,X            ; turn round at the edge
        CMP     #1
        BEQ     MOVRC7
        CMP     #COLS
        BNE     MOVRC9
MOVRC7  LDA     AD,X
        LDY     #RIGHT
        CMP     #LEFT
        BEQ     MOVRC8
        LDY     #LEFT
        CMP     #RIGHT
        BNE     MOVRC9
MOVRC8  STY     AD,X
;
MOVRC9  LDA     AD,X
        CMP     #FALLNG
        BEQ     MOVR10
        JSR     ONSOL
        BEQ     MOVR10
        LDA     #FALLNG
        STA     AR,X
;
MOVR10  LDA     AD,X            ; rolls over a ladder: perhaps down
        CMP     #LEFT
        BEQ     MOVR11
        CMP     #RIGHT
        BNE     MOVR14
MOVR11  JSR     BELOW
        CMP     #'H'
        BNE     MOVR14
        LDA     #4
        JSR     RAND
        TAY
        LDA     ROLLS,Y
        STA     AR,X
;
MOVR14  JSR     HERE            ; eaten?
        CMP     #'*'
        BNE     MOVREQ
        JSR     NEWRCK
;
; Something asked: is that possible now?
;
MOVREQ  LDA     AR,X
        CMP     #NONE
        BNE     MOVRQ0
        JMP     MOVDO
MOVRQ0  LDY     AD,X
        CPY     #JMPUP
        BEQ     MOVRQ3
        CPY     #JMPRGT
        BEQ     MOVRQ1
        CPY     #JMPLFT
        BEQ     MOVRQ1
        CPY     #FALLNG
        BEQ     MOVRQ5
        CMP     #STOPPD
        BEQ     MOVRQ2
        CMP     #LEFT           ; not the direction it already has
        BEQ     MOVRQ4
        CMP     #RIGHT
        BEQ     MOVRQ4
        CPY     #LEFT
        BEQ     MOVRQ5
        CPY     #RIGHT
        BEQ     MOVRQ5
        CMP     #UP
        BEQ     MOVRQ6
        CMP     #DOWN
        BEQ     MOVRQ6
        CMP     #FALLNG
        BNE     MOVRQ5
        CPY     #UP
        BEQ     MOVRQ5
        CPY     #DOWN
        BEQ     MOVRQ5
        BNE     MOVRQ6
MOVRQ1  CMP     #STOPPD         ; jumping left or right: only stop
        BNE     MOVRQ5
        BEQ     MOVRQ6
MOVRQ2  CPY     #STOPPD         ; stop
        BEQ     MOVRQ5
        CPY     #PENDNG
        BEQ     MOVRQ5
        BNE     MOVRQ6
MOVRQ3  LDY     #JMPLFT         ; jumping up: go left or right
        CMP     #LEFT
        BEQ     MOVR3A
        LDY     #JMPRGT
        CMP     #RIGHT
        BNE     MOVRQ5
MOVR3A  STY     AD,X
        JMP     MOVRQ5
MOVRQ4  CMP     AD,X
        BEQ     MOVRQ5
MOVRQ6  JSR     UPDDIR
;
; Start a jump, or go up or down a ladder
;
MOVRQ5  LDA     AR,X
        CMP     #JUMP
        BNE     MOVJP4
        JSR     ONSOL
        BNE     MOVJP3
        LDY     AD,X
        LDA     JMPDIR,Y
        BEQ     MOVDO           ; not possible
        STA     AD,X
        TAY
        LDA     JMPREQ,Y
        STA     AR,X
        LDA     #1
        STA     AJ,X
        BNE     MOVDO
MOVJP3  LDY     AD,X            ; in the air: afterwards go on like this
        LDA     JMPAIR,Y
        BEQ     MOVDO
        STA     AR,X
        BNE     MOVDO
MOVJP4  CMP     #UP
        BNE     MOVJP5
        JSR     HERE
        CMP     #'H'
        BNE     MOVDO
        LDA     #UP
        BNE     MOVJP7
MOVJP5  CMP     #DOWN
        BNE     MOVDO
        JSR     HERE
        CMP     #'H'
        BEQ     MOVJP6
        JSR     BELOW
        CMP     #'H'
        BNE     MOVDO
MOVJP6  LDA     #DOWN
MOVJP7  STA     AD,X
        LDA     #NONE
        STA     AR,X
;
; Do it
;
MOVDO   LDA     AD,X
        CMP     #JMPRGT
        BCC     MOVD1
        JMP     MOVJMP
MOVD1   CMP     #FALLNG
        BEQ     MOVFAL
        CMP     #LEFT
        BEQ     MOVLFT
        CMP     #RIGHT
        BEQ     MOVRGT
        CMP     #UP
        BEQ     MOVUP
        CMP     #DOWN
        BEQ     MOVDWN
        CMP     #STOPPD
        BNE     MOVD2
        JSR     ONSOL
        BEQ     MOVD2
        LDA     #FALLNG
MOVSTD  STA     AD,X
MOVD2   JMP     MOVEND
;
MOVFAL  JSR     ONSOL
        BEQ     MOVFA1
        INC     AY,X
        BNE     MOVD2
MOVFA1  LDA     AR,X            ; landed: go on as before
        CMP     #NONE
        BNE     MOVSTD
MOVSTP  LDA     #STOPPD
        STA     AR,X
        BNE     MOVD2
;
MOVUP   JSR     ABOVE
        LDY     #2
MOVUP1  CMP     CLIMB,Y
        BEQ     MOVUP2
        DEY
        BPL     MOVUP1
MOVUP3  LDA     #STOPPD
        BNE     MOVSTD
MOVUP2  DEC     AY,X
        BNE     MOVD2
;
MOVDWN  JSR     BELOW
        LDY     #5
MOVDW1  CMP     CLIMB,Y
        BEQ     MOVDW2
        DEY
        BPL     MOVDW1
        BMI     MOVUP3
MOVDW2  INC     AY,X
        BNE     MOVD2
;
MOVLFT  JSR     ONSOL
        BNE     MOVOFF
        LDA     AX,X
        SEC
        SBC     #1
        PHA
        JSR     EMPTY
        PLA
        BCC     MOVSTP
        STA     AX,X
        BCS     MOVD2
MOVRGT  JSR     ONSOL
        BNE     MOVOFF
        LDA     AX,X
        CLC
        ADC     #1
        PHA
        JSR     EMPTY
        PLA
        BCC     MOVSTP
        STA     AX,X
        BCS     MOVD2
MOVOFF  LDA     AD,X            ; stepped into the void: fall, and go on
        STA     AR,X            ; afterwards
        LDA     #FALLNG
        STA     AD,X
        JMP     MOVACT          ; look at everything again
;
MOVJMP  JSR     JMPSTP          ; next position of the jump
        TAY
        CLC
        LDA     AX,X
        ADC     DIRX,Y
        STA     NX
        CLC
        LDA     AY,X
        ADC     DIRY,Y
        STA     NY
        LDY     NX
        BEQ     MOVJM4          ; out of the field
        CPY     #COLS+1
        BCS     MOVJM4
        JSR     CELL
        CMP     #'='
        BEQ     MOVJM2
        CMP     #'|'
        BEQ     MOVJM2
        CMP     #'-'
        BEQ     MOVJM2
        PHA
        LDA     NX
        STA     AX,X
        LDA     NY
        STA     AY,X
        PLA
        CMP     #'H'
        BEQ     MOVJM1
        INC     AJ,X            ; in the air
        JSR     JMPSTP
        CMP     #JMPEND
        BNE     MOVEND
        JSR     UPDDIR
        JMP     MOVJM6
MOVJM1  LDA     #STOPPD         ; caught a ladder
        STA     AD,X
        LDA     #NONE
        STA     AR,X
        BNE     MOVJM6
MOVJM2  JSR     ONSOL           ; bumped into something
        BNE     MOVJM3
        JSR     UPDDIR
        JMP     MOVJM6
MOVJM3  LDY     AD,X
        LDA     JMPREQ,Y
        BNE     MOVJM5
MOVJM4  JSR     ONSOL
        BNE     MOVJ4A
        JSR     UPDDIR
        JMP     MOVEND
MOVJ4A  LDA     #STOPPD
MOVJM5  STA     AR,X
        LDA     #FALLNG
        STA     AD,X
MOVJM6  LDA     #0
        STA     AJ,X
;
MOVEND  LDA     AX,X            ; stay in the field
        BNE     MOVEN1
        LDA     #1
        BNE     MOVEN2
MOVEN1  CMP     #COLS+1
        BCC     MOVEN3
        LDA     #COLS
MOVEN2  STA     AX,X
        LDA     #STOPPD
        STA     AD,X
        LDA     #NONE
        STA     AR,X
MOVEN3  CPX     #0              ; the Lad shows what he does
        BNE     MOVEN4
        LDY     AD
        LDA     LADCHR,Y
        BEQ     MOVEN4
        STA     AC
MOVEN4  RTS
;
JMPSTP  LDA     AD,X            ; A = step AJ of the jump of actor X
        SEC
        SBC     #JMPRGT
        ASL     A
        ASL     A
        ASL     A
        ADC     AJ,X
        TAY
        LDA     JPATH,Y
        RTS
;
ROLLS   .BYTE   LEFT,RIGHT,DOWN,DOWN
CLIMB   .TEXT   "H&$ ^."        ; up through 3, down through 6
;
; A moving jump is up twice, along twice and down twice. Number 0 is not used.
;
JPATH   .BYTE   STOPPD,UPRGHT,UPRGHT,RIGHT,RIGHT,DNRGHT,DNRGHT,JMPEND
        .BYTE   STOPPD,UP,UP,STOPPD,DOWN,DOWN,JMPEND,JMPEND
        .BYTE   STOPPD,UPLEFT,UPLEFT,LEFT,LEFT,DNLEFT,DNLEFT,JMPEND
;
; By what it does, 0 to 15
;
DIRX    .BYTE   0,0,0,0,1,1,1,0,$FF,$FF,$FF,0
DIRY    .BYTE   0,0,0,$FF,$FF,0,1,1,1,0,$FF,1
JMPDIR  .BYTE   0,0,JMPUP,0,0,JMPRGT,0,0,0,JMPLFT,0,JMPUP
        .BYTE   0,JMPRGT,0,JMPLFT
JMPREQ  .BYTE   0,0,0,0,0,0,0,0,0,0,0,0,0,RIGHT,STOPPD,LEFT
JMPAIR  .BYTE   0,0,0,0,0,0,0,0,0,0,0,STOPPD,0,RIGHT,STOPPD,LEFT
LADCHR  .BYTE   0,0,"g","p",0,"p",0,"p",0,"q",0,"b",0,"p",0,"q"
;
;----------------------------------------------------------------------
; Show the Lad and the rocks where they have changed
;----------------------------------------------------------------------
;
SHOW    LDX     #0
SHOW1   STX     ACT
        LDA     AC,X
        CPX     #0
        BEQ     SHOW2
        LDY     AD,X
        BNE     SHOW2
        LDA     #0              ; a waiting rock is not shown
SHOW2   STA     TMP
        LDA     AX,X
        CMP     SX,X
        BNE     SHOW3
        LDA     AY,X
        CMP     SY,X
        BNE     SHOW3
        LDA     TMP
        CMP     SC,X
        BEQ     SHOW8
        LDA     TMP             ; same place, other character
        BEQ     SHOW4
        JSR     SHWNEW
        JMP     SHOW7
SHOW3   LDA     AX,X            ; in the order of the cursor
        CMP     SX,X
        BCS     SHOW5
        JSR     SHWNEW
SHOW4   JSR     SHWOLD
        JMP     SHOW7
SHOW5   JSR     SHWOLD
        JSR     SHWNEW
SHOW7   LDX     ACT
        LDA     AX,X
        STA     SX,X
        LDA     AY,X
        STA     SY,X
        LDA     TMP
        STA     SC,X
SHOW8   LDX     ACT
        INX
        CPX     NROCK
        BCC     SHOW1
        BEQ     SHOW1
        RTS
;
SHWOLD  LDX     ACT
        LDA     SC,X
        BEQ     SHWNO
        LDA     SX,X
        STA     COL
        LDA     SY,X
        JMP     SHWROW
SHWNEW  LDX     ACT
        LDA     TMP
        BEQ     SHWNO
        LDA     AX,X
        STA     COL
        LDA     AY,X
SHWROW  STA     ROW
;
; Draw what can be seen at ROW, COL: a rock, the Lad or the field
;
DRAWSE
        JSR     IOPOLL
        LDX     NROCK
DRAWS1  LDA     AD,X
        BEQ     DRAWS2
        LDA     AX,X
        CMP     COL
        BNE     DRAWS2
        LDA     AY,X
        CMP     ROW
        BNE     DRAWS2
        LDA     AC,X
        BNE     DRAWS4
DRAWS2  DEX
        BNE     DRAWS1
        LDA     AX
        CMP     COL
        BNE     DRAWS3
        LDA     AY
        CMP     ROW
        BNE     DRAWS3
        LDA     AC
        BNE     DRAWS4
DRAWS3  LDY     COL
        LDA     ROW
        JSR     CELL
DRAWS4  JMP     DRAWCH
SHWNO   RTS
;
; The whole screen
;
DRWMAP  JSR     CLRSCR
        LDA     #1
        STA     ROW
DRWMP1  LDA     #1
        STA     COL
DRWMP2  LDY     COL
        LDA     ROW
        JSR     CELL
        CMP     #$20
        BEQ     DRWMP3
        JSR     DRAWCH
DRWMP3  INC     COL
        LDA     COL
        CMP     #COLS+1
        BNE     DRWMP2
        INC     ROW
        LDA     ROW
        CMP     #ROWS+1
        BNE     DRWMP1
        LDX     #MAXACT-1       ; nothing shown yet
        LDA     #0
DRWMP4  STA     SC,X
        DEX
        BPL     DRWMP4
        JSR     SHOW
        LDX     #TSTAT&$FF
        LDA     #TSTAT/256
        JSR     PRMSG
        JSR     SHWLAD
        LDA     #21
        STA     ROW
        LDA     #20
        STA     COL
        LDA     SHOWNL
        JSR     PRBYTE
        JSR     SHWSCO
        JSR     SHWBON
        LDX     #TREADY&$FF
        LDA     #TREADY/256
        JSR     PRMSG
        JSR     SECOND
        JSR     FLKEYS
CLRMSG  LDX     #TBLANK&$FF
        LDA     #TBLANK/256
        JMP     PRMSG
;
SHWLAD  LDA     #21
        STA     ROW
        LDA     #5
        STA     COL
        LDA     LADS
        JMP     PRBYTE
SHWBON  LDA     #21
        STA     ROW
        LDA     #71
        STA     COL
        LDA     BONUS
        JMP     PRBYTE
SHWSCO  LDA     #21
        STA     ROW
        LDA     #36
        STA     COL
        LDA     SCORE
        STA     PROD
        LDA     SCORE+1
        STA     PROD+1
        JMP     PRNUM
;
;----------------------------------------------------------------------
; Score
;----------------------------------------------------------------------
;
SCOADD  CLC                     ; add A to the score, with a beep
        ADC     SCORE
        STA     SCORE
        BCC     SCOAD1
        INC     SCORE+1
SCOAD1  JSR     BEEP
;
SCONEW  LDA     SCORE           ; time for an extra Lad?
        CMP     NEXTL
        LDA     SCORE+1
        SBC     NEXTL+1
        BCC     SHWSCO
        CLC
        LDA     NEXTL
        ADC     #NEWLAD
        STA     NEXTL
        BCC     SCONE1
        INC     NEXTL+1
SCONE1  LDA     LADS
        CMP     #99
        BCS     SCONE2
        INC     LADS
SCONE2  JSR     SHWLAD
        JMP     SHWSCO
;
; Level done: the bonus time is added to the score
;
MONEY   LDX     #THOOKA&$FF
        LDA     #THOOKA/256
        JSR     PRMSG
        JSR     BEEP
        LDA     #98
        JSR     DELAY
        JSR     CLRMSG
        LDA     #98
        JSR     DELAY
        INC     SCORE
        BNE     MONEY1
        INC     SCORE+1
MONEY1  DEC     BONUS
        JSR     SHWSCO
        JSR     SHWBON
        LDA     BONUS
        BNE     MONEY
        JMP     SCONEW
;
; Is rock X at the Lad? Then EVENT is 1. Points if he jumps over it.
;
HIT     LDA     AX
        CMP     AX,X
        BNE     HIT3
        LDA     AY,X            ; how far is the rock below the Lad?
        SEC
        SBC     AY
        BEQ     HIT4
        CMP     #1
        BEQ     HIT2
        CMP     #2
        BNE     HIT3
        LDA     AY
        CLC
        ADC     #2
        LDY     AX
        JSR     CELL
        CMP     #$20
        BNE     HIT3
HIT2    LDA     AY
        CLC
        ADC     #1
        LDY     AX
        JSR     CELL
        CMP     #$20
        BNE     HIT3
        LDA     #2
        JSR     SCOADD
        LDX     ACT
HIT3    RTS
HIT4    LDA     #1
        STA     EVENT
        RTS
;
;----------------------------------------------------------------------
; One step of the game. Sets EVENT when the Lad dies or is ready.
;----------------------------------------------------------------------
;
TICK    LDA     #0
        STA     EVENT
        LDX     SPEED           ; every 3 seconds one bonus point less
        CLC
        LDA     BTICK
        ADC     MILLIS,X
        STA     BTICK
        BCC     TICK1
        INC     BTICK+1
TICK1   LDA     BTICK
        CMP     #BONUST&$FF
        LDA     BTICK+1
        SBC     #BONUST/256
        BCC     TICK2
        STA     BTICK+1
        LDA     BTICK
        SBC     #BONUST&$FF
        STA     BTICK
        DEC     BONUS
        BEQ     TICK1A
        BPL     TICK1B
TICK1A  JMP     TICKD
TICK1B  JSR     SHWBON
;
TICK2   LDA     PEND            ; waiting rocks may start
        BEQ     TICK6
        LDX     #0
        STX     PEND
TICK3   INX
        LDA     AD,X
        BNE     TICK5
        LDA     #10
        JSR     RAND
        CMP     #0
        BNE     TICK4
        LDA     #FALLNG
        STA     AR,X
        BNE     TICK5
TICK4   INC     PEND
TICK5   CPX     NROCK
        BNE     TICK3
;
TICK6   LDA     AD              ; the Lad
        CMP     #STOPPD
        BNE     TICK7
        LDA     AR
        CMP     #NONE
        BEQ     TICK10
TICK7   LDA     AX
        STA     OLDX
        LDA     AY
        STA     OLDY
        LDX     #0
        STX     ACT
        JSR     MOVACT
        LDA     AY
        CMP     OLDY
        BNE     TICK8
        LDY     OLDX
        CPY     AX
        BEQ     TICK8
        CLC                     ; he walked: a floor of - disappears
        ADC     #1
        STA     ROW
        JSR     CELL
        CMP     #'-'
        BNE     TICK8
        LDA     #$20
        STA     (PTR),Y
        STY     COL
        JSR     DRAWSE
        LDX     #0
TICK8   JSR     HERE
        CMP     #'$'
        BEQ     TICKW
        CMP     #'^'
        BEQ     TICKD
        CMP     #'.'
        BEQ     TICK9
        CMP     #'&'
        BNE     TICK10
        LDA     #$20            ; a statue
        STA     (PTR),Y
        LDA     BONUS
        JSR     SCOADD
        JMP     TICK10
;
TICKW   LDA     #2
        BNE     TICKD1
TICKD   LDA     #1
TICKD1  STA     EVENT
        RTS
;
TICK9   LDA     #5              ; a ball: bounce in some direction
        JSR     RAND
        TAY
        LDA     BALLD,Y
        STA     AD
        LDA     BALLR,Y
        STA     AR
        LDA     BALLJ,Y
        STA     AJ
;
TICK10  LDX     #1              ; the rocks
TICK11  STX     ACT
        LDA     AD,X
        BEQ     TICK12
        JSR     HIT
        LDA     EVENT
        BNE     TICK14
TICK12  JSR     MOVACT
        LDA     AD,X
        BEQ     TICK13
        JSR     HIT
        LDA     EVENT
        BNE     TICK14
TICK13  INX
        CPX     NROCK
        BCC     TICK11
        BEQ     TICK11
TICK14  RTS
;
BALLD   .BYTE   LEFT,RIGHT,JMPUP,JMPLFT,JMPRGT
BALLR   .BYTE   NONE,NONE,STOPPD,LEFT,RIGHT
BALLJ   .BYTE   0,0,1,1,1
;
MILLIS  .BYTE   100,50,25,13,7  ; time of a step at the 5 speeds
UNITS   .BYTE   98,49,24,13,7   ; the same for the timer
;
;----------------------------------------------------------------------
; The Lad dies
;----------------------------------------------------------------------
;
DEATH   LDX     #0
DEATH1  TXA
        PHA
        LDA     AX
        STA     COL
        LDA     AY
        STA     ROW
        LDA     DEADCH,X
        JSR     DRAWCH
        JSR     BEEP
        LDA     #146
        JSR     DELAY
        PLA
        TAX
        INX
        CPX     #11
        BNE     DEATH1
        DEC     LADS
        JMP     SHWLAD
;
DEADCH  .TEXT   "pbdqpbdq--_"
;
;----------------------------------------------------------------------
; Main program
;----------------------------------------------------------------------
;
START   CLD
        LDX     #$FF
        TXS
        LDA     #0
        LDX     #$10
START1  STA     0,X             ; clear page zero
        INX
        CPX     #ZPEND
        BNE     START1
        JSR     IOINIT
        LDA     #$FF
        STA     LAST
        STA     LAST+1
        LDA     #1
        STA     SOUND
;
MENU    JSR     FLKEYS
        JSR     CLRSCR
        LDX     #TMENU&$FF
        LDA     #TMENU/256
        JSR     PRMSG
        LDA     #18
        STA     ROW
        LDA     #51
        STA     COL
        LDA     HIGH
        STA     PROD
        LDA     HIGH+1
        STA     PROD+1
        JSR     PRNUM
        LDA     LAST
        AND     LAST+1
        CMP     #$FF
        BEQ     MENU1
        LDX     #TLAST&$FF
        LDA     #TLAST/256
        JSR     PRMSG
        LDA     #51
        STA     COL
        LDA     LAST
        STA     PROD
        LDA     LAST+1
        STA     PROD+1
        JSR     PRNUM
MENU1   LDA     #16             ; settings
        STA     ROW
        LDA     #51
        STA     COL
        LDX     SPEED
        INX
        TXA
        JSR     PRBYTE
        LDX     #TSNDON&$FF
        LDA     #TSNDON/256
        LDY     SOUND
        BNE     MENU2
        LDX     #TSNDOF&$FF
        LDA     #TSNDOF/256
MENU2   JSR     PRMSG
;
        JSR     WAITKY
        LDA     RAWCH
        CMP     #3              ; control C
        BEQ     QUIT
        AND     #$5F
        CMP     #'P'
        BEQ     GAME
        CMP     #'E'
        BEQ     QUIT
        CMP     #'S'
        BNE     MENU3
        LDA     SOUND
        EOR     #1
        STA     SOUND
        JSR     BEEP
        JMP     MENU1
MENU3   CMP     #'L'
        BNE     MENU1
        LDX     SPEED
        INX
        CPX     #5
        BNE     MENU4
        LDX     #0
MENU4   STX     SPEED
        JMP     MENU1
;
QUIT    LDX     #TRESET-TCLEAR
        JSR     CLRSC1
        JSR     IOSEND
        JMP     IOEXIT
;
GAME    LDA     SEED            ; must not be 0
        ORA     SEED+1
        BNE     GAME1
        INC     SEED
GAME1   LDA     #5
        STA     LADS
        LDA     #1
        STA     LEVEL
        STA     SHOWNL
        STA     CYCLE
        LDA     #0
        STA     SCORE
        STA     SCORE+1
        STA     NEXTL+1
        LDA     #NEWLAD
        STA     NEXTL
;
NEWLEV  JSR     LOADMP
;
AGAIN   LDA     CYCLE           ; less bonus time in the next rounds
        ASL     A
        EOR     #$FF
        SEC
        ADC     INITB
        CLC
        ADC     #2
        STA     BONUS
        LDA     STARTX
        STA     AX
        LDA     STARTY
        STA     AY
        LDA     #STOPPD
        STA     AD
        LDA     #NONE
        STA     AR
        LDA     #0
        STA     AJ
        STA     BTICK
        STA     BTICK+1
        LDA     #'g'
        STA     AC
        LDX     #1
AGAIN1  JSR     NEWRCK
        INX
        CPX     NROCK
        BCC     AGAIN1
        BEQ     AGAIN1
        JSR     DRWMAP
;
STEP    LDX     SPEED
        LDA     UNITS,X
        JSR     IOTIME
        JSR     TICK
        JSR     SHOW
        JSR     FLUSH
        JSR     IOWAIT
        LDA     EVENT
        BNE     STEP5
;
STEP2   JSR     GETKEY          ; the last key counts
        CMP     #KNONE
        BEQ     STEP
        BMI     STEP3
        STA     AR
        BPL     STEP2
STEP3   CMP     #KCTRLC
        BEQ     STEP4
        LDX     #TPAUSE&$FF     ; ESC: pause
        LDA     #TPAUSE/256
        JSR     PRMSG
STEP3A  JSR     WAITKY
        CMP     #KCTRLC
        BEQ     STEP4
        LDA     RAWCH
        CMP     #$0D
        BNE     STEP3A
        JSR     CLRMSG
        JMP     STEP
STEP4   JMP     MENU
;
STEP5   CMP     #1
        BEQ     STEP7
        JSR     MONEY           ; at the treasure
        INC     SHOWNL
        LDA     LEVEL
        CMP     #7
        BEQ     STEP6
        LDA     CYCLE
        CMP     LEVEL
        BCC     STEP6
        INC     LEVEL
        JMP     NEWLEV
STEP6   LDA     #1              ; back to the first level, one more
        STA     LEVEL           ; in the next round
        INC     CYCLE
        JMP     NEWLEV
;
STEP7   JSR     DEATH
        LDA     LADS
        BEQ     OVER
        JMP     AGAIN
;
OVER    LDA     SCORE
        STA     LAST
        LDA     SCORE+1
        STA     LAST+1
        LDA     HIGH
        CMP     SCORE
        LDA     HIGH+1
        SBC     SCORE+1
        BCS     STEP4
        LDA     SCORE
        STA     HIGH
        LDA     SCORE+1
        STA     HIGH+1
        JSR     CLRSCR
        LDX     #TYAHOO&$FF
        LDA     #TYAHOO/256
        JSR     PRMSG
        LDX     CYCLE           ; what do we think of it?
        CPX     #7
        BCC     OVER1
        LDX     #7
OVER1   LDA     PRAISH-1,X
        PHA
        LDA     PRAISL-1,X
        TAX
        PLA
        JSR     PRMSG
        JSR     SECOND
        JSR     FLKEYS
OVER2   JSR     WAITKY
        CMP     #JUMP
        BNE     OVER2
        JMP     MENU
;
;----------------------------------------------------------------------
; Texts
;----------------------------------------------------------------------
;
TMENU
        .BYTE   1,16,"LL",$95,"dd",$87,"dd",0
        .BYTE   2,16,"LL",$95,"dd",$87,"dd",$96,"tm",0
        .BYTE   3,16,"LL",$89,"aaaa",$85,"ddddd"
        .BYTE   $84,"ddddd",$84,"eeee",$83,"rrrrrrr",0
        .BYTE   4,16,"LL",$88,"aa",$82,"aa",$83,"dd",$82,"dd",$83
        .BYTE   "dd",$82,"dd",$83,"ee",$82,"ee",$82,"rr",$84,"rr",0
        .BYTE   5,16,"LL",$88,"aa",$82,"aa",$83,"dd",$82
        .BYTE   "dd",$83,"dd",$82,"dd",$83,"eeeeee",$82,"rr",0
        .BYTE   6,16,"LL",$88,"aa",$82,"aa",$83,"dd",$82
        .BYTE   "dd",$83,"dd",$82,"dd",$83,"ee",$86,"rr",0
        .BYTE   7,16,"LLLLLLLL",$83,"aaa aa",$83,"ddd dd"
        .BYTE   $83,"ddd dd",$83,"eeee",$83,"rr",0
        .BYTE   9,40,"Version : KIM-1",0
        .BYTE   10,1,"(c) 1982, 1983 Yahoo Software",0
        .BYTE   11,1,"10970 Ashton Ave.  Suite 312",0
        .BYTE   11,40,"Up = 8  Down = 2  Left = 4  Right = 6",0
        .BYTE   12,1,"Los Angeles, Ca  90024",0
        .BYTE   12,40,"or the cursor keys",0
        .BYTE   13,40,"Jump = Space   Stop = Other   Pause = ESC",0
        .BYTE   15,1,"P = Play game",0
        .BYTE   16,1,"L = Change level of difficulty",$89,"Play speed:",0
        .BYTE   17,1,"S = Sound",$9E,"Sound     :",0
        .BYTE   18,1,"E = Exit Ladder",$98,"High score:",$85,"00",0
        .BYTE   21,1,"Get the treasure $ before the bonus time runs out.",0
        .BYTE   22,1,"Touch the statues & for points, beware of the rocks o"
        .BYTE   " and the fire ^.",0
        .BYTE   0
TLAST   .BYTE   19,40,"Last score:",$85,"00",0,0
TSNDON  .BYTE   17,53," on",0,0
TSNDOF  .BYTE   17,53,"off",0,0
TSTAT   .BYTE   21,1,"Lads",$8A,"Level",$8A,"Score",$86,"00",$91
        .BYTE   "Bonus time",$86,"00",0,0
TREADY  .BYTE   23,1,"Get ready!",0,0
THOOKA  .BYTE   23,1,"Hooka!",0,0
TPAUSE  .BYTE   23,1,"Type RETURN to continue:",0,0
TBLANK  .BYTE   23,1,"                        ",0,0
TYAHOO  .BYTE   7,10,"YAHOO! YAHOO! YAHOO! YAHOO! YAHOO! YAHOO! YAHOO!",0
        .BYTE   11,1,"You have the new high score. Press space.",0
        .BYTE   0
PRAIS1  .BYTE   9,1,"You really don't deserve this but...",0,0
PRAIS2  .BYTE   9,1,"Not bad for a young Lad",0,0
PRAIS3  .BYTE   9,1,"Amazing!  You rate!!",0,0
PRAIS4  .BYTE   9,1,"Looks like we have a Lad-Der here",0,0
PRAIS5  .BYTE   9,1,"Yeah! Now you are a Lad-Wiz!",0,0
PRAIS6  .BYTE   9,1,"Wow! You are now a Lad-Guru!",0,0
PRAIS7  .BYTE   9,1,"You are a true Lad-Master!!!",0,0
PRAISL  .BYTE   PRAIS1&$FF,PRAIS2&$FF,PRAIS3&$FF,PRAIS4&$FF
        .BYTE   PRAIS5&$FF,PRAIS6&$FF,PRAIS7&$FF
PRAISH  .BYTE   PRAIS1/256,PRAIS2/256,PRAIS3/256,PRAIS4/256
        .BYTE   PRAIS5/256,PRAIS6/256,PRAIS7/256
;
;----------------------------------------------------------------------
; Tables
;----------------------------------------------------------------------
;
; Addresses of the rows
;
ROWL
        .BYTE   (FIELD+(80*0))&$FF,(FIELD+(80*1))&$FF,(FIELD+(80*2))&$FF
        .BYTE   (FIELD+(80*3))&$FF,(FIELD+(80*4))&$FF,(FIELD+(80*5))&$FF
        .BYTE   (FIELD+(80*6))&$FF,(FIELD+(80*7))&$FF,(FIELD+(80*8))&$FF
        .BYTE   (FIELD+(80*9))&$FF,(FIELD+(80*10))&$FF,(FIELD+(80*11))&$FF
        .BYTE   (FIELD+(80*12))&$FF,(FIELD+(80*13))&$FF,(FIELD+(80*14))&$FF
        .BYTE   (FIELD+(80*15))&$FF,(FIELD+(80*16))&$FF,(FIELD+(80*17))&$FF
        .BYTE   (FIELD+(80*18))&$FF,(FIELD+(80*19))&$FF,(FIELD+(80*20))&$FF
        .BYTE   (FIELD+(80*21))&$FF
ROWH
        .BYTE   (FIELD+(80*0))/256,(FIELD+(80*1))/256,(FIELD+(80*2))/256
        .BYTE   (FIELD+(80*3))/256,(FIELD+(80*4))/256,(FIELD+(80*5))/256
        .BYTE   (FIELD+(80*6))/256,(FIELD+(80*7))/256,(FIELD+(80*8))/256
        .BYTE   (FIELD+(80*9))/256,(FIELD+(80*10))/256,(FIELD+(80*11))/256
        .BYTE   (FIELD+(80*12))/256,(FIELD+(80*13))/256,(FIELD+(80*14))/256
        .BYTE   (FIELD+(80*15))/256,(FIELD+(80*16))/256,(FIELD+(80*17))/256
        .BYTE   (FIELD+(80*18))/256,(FIELD+(80*19))/256,(FIELD+(80*20))/256
        .BYTE   (FIELD+(80*21))/256
;
; The levels, packed, see LOADMP. Each starts with the bonus time and the
; number of rocks. In a level:
;
;  p  the Lad starts here            |  wall
;  V  dispenser, rocks come out      H  ladder
;  *  eater, rocks disappear         =  floor
;  $  treasure, the end              -  floor you can walk on once
;  &  statue                         ^  fire
;  .  rubber ball
;
LEVL    .BYTE   LEV1&$FF,LEV2&$FF,LEV3&$FF,LEV4&$FF
        .BYTE   LEV5&$FF,LEV6&$FF,LEV7&$FF
LEVH    .BYTE   LEV1/256,LEV2/256,LEV3/256,LEV4/256
        .BYTE   LEV5/256,LEV6/256,LEV7/256
;
; Easy Street
;
LEV1    .BYTE   35,5
        .BYTE   $A6,$56,$90,$24,$00,$B8,$48,$00,$8F,$48,$A7,$48
        .BYTE   $00,$86,$C8,$48,$F1,$00,$8F,$48,$00,$8F,$48,$00
        .BYTE   $8F,$48,$89,$48,$9C,$48,$00,$CF,$48,$C9,$48,$D1
        .BYTE   $82,$C7,$48,$D4,$8F,$26,$89,$48,$9C,$48,$89,$7C
        .BYTE   $86,$7C,$00,$B8,$48,$88,$45,$61,$73,$79,$80,$53
        .BYTE   $74,$72,$65,$65,$74,$00,$8F,$48,$A7,$48,$00,$86
        .BYTE   $C8,$48,$C9,$48,$C8,$81,$D6,$00,$8F,$48,$00,$8F
        .BYTE   $48,$00,$8F,$48,$A7,$48,$00,$D7,$80,$D5,$80,$C8
        .BYTE   $48,$CD,$00,$B8,$48,$00,$B8,$48,$00,$2A,$83,$70
        .BYTE   $B2,$48,$93,$2A,$FF,$CE
;
; Long Island
;
LEV2    .BYTE   45,8
        .BYTE   $BF,$89,$24,$00,$BF,$82,$26,$85,$48,$00,$83,$48
        .BYTE   $86,$7C,$56,$B4,$56,$7C,$84,$48,$00,$C3,$48,$D6
        .BYTE   $80,$D8,$80,$D5,$00,$83,$48,$00,$83,$48,$00,$83
        .BYTE   $48,$93,$26,$80,$7C,$98,$2E,$80,$2E,$91,$48,$00
        .BYTE   $D9,$80,$C5,$81,$D2,$80,$D2,$48,$C1,$00,$BF,$89
        .BYTE   $48,$00,$A1,$7C,$A6,$48,$00,$83,$48,$9C,$7C,$90
        .BYTE   $2E,$81,$2E,$91,$48,$00,$C3,$48,$D4,$82,$C5,$81
        .BYTE   $CF,$81,$D5,$00,$83,$48,$00,$83,$48,$95,$7C,$00
        .BYTE   $83,$48,$95,$7C,$97,$2E,$82,$2E,$90,$48,$00,$D8
        .BYTE   $81,$C7,$83,$CD,$82,$D1,$48,$C1,$00,$BF,$89,$48
        .BYTE   $00,$CD,$95,$7C,$A4,$48,$00,$80,$4C,$6F,$6E,$67
        .BYTE   $80,$49,$73,$6C,$61,$6E,$64,$80,$7C,$82,$70,$88
        .BYTE   $2A,$87,$7C,$90,$2A,$92,$48,$00,$FF,$CE
;
; Ghost Town
;
LEV3    .BYTE   35,5
        .BYTE   $9B,$56,$8E,$56,$8A,$56,$8E,$24,$00,$BF,$86,$03
        .BYTE   $24,$00,$84,$70,$83,$48,$B3,$48,$85,$05,$24,$82
        .BYTE   $48,$C9,$48,$C2,$AF,$C0,$48,$CD,$48,$89,$48,$B3
        .BYTE   $48,$8D,$48,$89,$48,$9D,$26,$94,$48,$8D,$48,$84
        .BYTE   $CD,$82,$C3,$84,$C0,$83,$C5,$83,$C0,$82,$C3,$83
        .BYTE   $C4,$48,$C4,$88,$48,$83,$47,$8D,$03,$5E,$83,$05
        .BYTE   $5E,$80,$04,$5E,$85,$04,$5E,$80,$03,$5E,$83,$03
        .BYTE   $5E,$94,$24,$83,$68,$BF,$80,$7C,$00,$83,$6F,$84
        .BYTE   $7C,$94,$48,$9C,$26,$86,$7C,$00,$83,$73,$84,$D5
        .BYTE   $48,$DD,$80,$CA,$00,$83,$74,$87,$26,$91,$48,$00
        .BYTE   $9F,$48,$00,$8D,$7C,$90,$48,$90,$48,$92,$48,$00
        .BYTE   $83,$54,$88,$D1,$48,$D0,$48,$D2,$48,$C6,$00,$83
        .BYTE   $6F,$AC,$48,$92,$48,$00,$83,$77,$BF,$80,$48,$00
        .BYTE   $83,$6E,$9A,$5E,$A4,$48,$00,$2A,$9D,$03,$5E,$A3
        .BYTE   $48,$86,$2A,$FF,$CE
;
; Tunnel Vision
;
LEV4    .BYTE   36,5
        .BYTE   $AB,$56,$96,$56,$00,$00,$84,$48,$8C,$48,$98,$7C
        .BYTE   $8F,$48,$00,$C4,$48,$C4,$2D,$2D,$C5,$48,$D9,$84
        .BYTE   $C2,$04,$2D,$C3,$48,$CA,$00,$84,$48,$8C,$48,$8F
        .BYTE   $7C,$26,$26,$96,$48,$00,$84,$48,$8C,$48,$8F,$D1
        .BYTE   $87,$48,$00,$84,$48,$8C,$48,$96,$74,$75,$6E,$6E
        .BYTE   $65,$6C,$81,$48,$89,$48,$00,$84,$48,$8A,$C6,$03
        .BYTE   $2D,$C2,$04,$2D,$D0,$48,$C0,$88,$48,$8A,$48,$00
        .BYTE   $84,$48,$88,$7C,$9A,$76,$69,$73,$69,$6F,$6E,$81
        .BYTE   $48,$89,$48,$8A,$48,$00,$84,$48,$88,$C8,$03,$2D
        .BYTE   $26,$85,$05,$2D,$CB,$48,$89,$48,$8A,$48,$00,$84
        .BYTE   $48,$8A,$48,$A0,$48,$80,$7C,$87,$48,$8A,$48,$00
        .BYTE   $84,$48,$8A,$48,$C8,$04,$2D,$C2,$04,$2D,$CF,$87
        .BYTE   $48,$81,$CD,$90,$48,$A7,$26,$82,$48,$00,$90,$48
        .BYTE   $A7,$7C,$82,$48,$00,$C3,$03,$2D,$C3,$85,$48,$A7
        .BYTE   $7C,$82,$48,$00,$7C,$88,$7C,$83,$CF,$03,$2D,$C2
        .BYTE   $03,$2D,$D2,$82,$48,$00,$7C,$82,$C2,$82,$7C,$B2
        .BYTE   $48,$87,$48,$83,$70,$00,$7C,$83,$24,$83,$7C,$B2
        .BYTE   $48,$84,$C2,$48,$C6,$7C,$2A,$81,$03,$24,$81,$2A
        .BYTE   $7C,$82,$2A,$8F,$2A,$86,$2A,$94,$2A,$48,$86,$2A
        .BYTE   $48,$00,$FF,$CE
;
; Point of No Return
;
LEV5    .BYTE   35,7
        .BYTE   $88,$24,$00,$88,$48,$B2,$56,$00,$88,$48,$00,$88
        .BYTE   $0D,$48,$84,$2E,$0E,$48,$99,$48,$83,$70,$00,$88
        .BYTE   $26,$92,$56,$8A,$48,$97,$C1,$48,$C9,$A8,$48,$99
        .BYTE   $48,$00,$82,$48,$A4,$48,$87,$2E,$90,$48,$00,$C2
        .BYTE   $48,$CD,$0B,$2D,$CB,$48,$C3,$95,$48,$00,$82,$48
        .BYTE   $B5,$48,$88,$48,$00,$82,$48,$B0,$C4,$48,$CD,$00
        .BYTE   $82,$48,$A4,$48,$8F,$48,$00,$82,$48,$8D,$26,$2E
        .BYTE   $2E,$03,$5E,$05,$2E,$5E,$2E,$2E,$5E,$80,$2E,$80
        .BYTE   $5E,$5E,$82,$48,$C1,$09,$2D,$84,$48,$00,$82,$48
        .BYTE   $88,$DB,$48,$83,$26,$8A,$48,$8C,$48,$00,$82,$48
        .BYTE   $88,$C2,$85,$C2,$85,$C2,$86,$48,$83,$09,$2D,$D0
        .BYTE   $48,$C5,$82,$48,$A4,$48,$9D,$48,$00,$82,$48,$99
        .BYTE   $26,$89,$48,$89,$26,$92,$48,$00,$82,$C9,$19,$2D
        .BYTE   $C6,$0A,$2D,$D2,$00,$00,$03,$5E,$2A,$88,$19,$5E
        .BYTE   $2A,$84,$2A,$0A,$5E,$2A,$50,$6F,$69,$6E,$74,$80
        .BYTE   $6F,$66,$80,$4E,$6F,$80,$52,$65,$74,$75,$72,$6E
        .BYTE   $2A,$04,$5E,$FF,$CE
;
; Bug City
;
LEV6    .BYTE   37,6
        .BYTE   $87,$42,$75,$67,$80,$43,$69,$74,$79,$8C,$08,$48
        .BYTE   $99,$56,$00,$9A,$03,$48,$85,$03,$48,$00,$82,$48
        .BYTE   $A9,$3E,$08,$6D,$00,$82,$48,$CE,$92,$D3,$89,$48
        .BYTE   $00,$82,$48,$8D,$7C,$C4,$86,$5C,$81,$2F,$88,$56
        .BYTE   $91,$C4,$48,$C9,$82,$48,$9B,$5C,$2F,$A1,$48,$00
        .BYTE   $82,$48,$A7,$7C,$80,$24,$94,$48,$00,$82,$48,$8A
        .BYTE   $48,$9B,$7C,$80,$48,$94,$48,$00,$82,$48,$86,$C3
        .BYTE   $48,$C6,$89,$70,$89,$7C,$26,$48,$83,$48,$8F,$48
        .BYTE   $00,$82,$48,$8A,$48,$8C,$D5,$48,$8A,$C5,$00,$82
        .BYTE   $48,$8A,$48,$85,$26,$7C,$9A,$48,$93,$48,$00,$82
        .BYTE   $48,$8A,$48,$85,$26,$7C,$93,$48,$85,$48,$84,$7D
        .BYTE   $7B,$87,$C4,$48,$C3,$00,$C2,$48,$C2,$26,$86,$48
        .BYTE   $86,$D4,$48,$85,$48,$93,$48,$00,$8E,$48,$9B,$48
        .BYTE   $85,$48,$93,$48,$00,$8E,$48,$9B,$48,$85,$26,$93
        .BYTE   $48,$00,$88,$C5,$48,$C2,$82,$C6,$83,$48,$83,$3C
        .BYTE   $3E,$83,$26,$9A,$48,$00,$A0,$48,$C9,$86,$C4,$84
        .BYTE   $C0,$84,$CB,$84,$7D,$69,$7B,$98,$48,$00,$2A,$9F
        .BYTE   $48,$AB,$2A,$FF,$CE
;
; GangLand
;
LEV7    .BYTE   32,6
        .BYTE   $93,$C0,$47,$61,$6E,$67,$80,$4C,$61,$6E,$64,$C0
        .BYTE   $9C,$56,$00,$92,$C1,$85,$5F,$81,$C1,$A5,$2E,$00
        .BYTE   $85,$70,$83,$48,$87,$7C,$81,$5B,$5D,$80,$7C,$5F
        .BYTE   $7C,$80,$7C,$91,$26,$93,$2E,$81,$48,$00,$CA,$48
        .BYTE   $87,$7C,$84,$7C,$5F,$7C,$80,$7C,$86,$48,$88,$C2
        .BYTE   $82,$D2,$48,$00,$85,$56,$83,$48,$87,$CC,$84,$48
        .BYTE   $C5,$9B,$48,$00,$8A,$48,$99,$48,$94,$26,$8B,$48
        .BYTE   $00,$8A,$48,$99,$48,$8F,$7C,$83,$7C,$8B,$48,$00
        .BYTE   $83,$48,$85,$48,$87,$03,$5E,$26,$26,$03,$5E,$80
        .BYTE   $26,$80,$5E,$81,$03,$5E,$80,$48,$8A,$48,$83,$7C
        .BYTE   $83,$CC,$48,$00,$83,$48,$C5,$48,$82,$D6,$48,$CA
        .BYTE   $48,$C4,$89,$26,$85,$48,$00,$83,$48,$A0,$48,$8A
        .BYTE   $48,$83,$7C,$88,$03,$26,$84,$48,$00,$83,$48,$A0
        .BYTE   $48,$8A,$48,$83,$7C,$87,$05,$26,$83,$48,$00,$83
        .BYTE   $48,$A0,$48,$8A,$48,$83,$7C,$83,$CC,$48,$00,$8D
        .BYTE   $C4,$06,$2D,$D0,$87,$48,$83,$7C,$86,$24,$84,$24
        .BYTE   $00,$A8,$7C,$87,$48,$83,$7C,$85,$03,$24,$82,$03
        .BYTE   $24,$00,$C3,$06,$2D,$C2,$9B,$7C,$87,$48,$83,$7C
        .BYTE   $84,$05,$24,$80,$05,$24,$00,$8B,$7C,$86,$C0,$93
        .BYTE   $7C,$80,$CC,$83,$CB,$00,$8B,$7C,$86,$24,$94,$5E
        .BYTE   $89,$26,$00,$8B,$7C,$0E,$5E,$85,$24,$80,$5E,$8D
        .BYTE   $C5,$00,$2A,$92,$2E,$85,$26,$82,$5E,$80,$48,$2A
        .BYTE   $5E,$93,$5E,$81,$5E,$86,$0C,$5E,$FF,$CE
;
PRGEND
        .END
