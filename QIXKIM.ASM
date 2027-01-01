; QIX for the KIM-1 with a VT100 compatible terminal
;
; 6502 version of the Free Pascal / Turbo Pascal game
;
;  Original QIX                 : unknown
;  Conversion to Turbo Pascal   : Jeff Duncan
;  7/12/84   R. Bartlein        : VT100 version
;  1986/1987 H. Zangger         : levels, extra life
;  1-JAN-2027                   : Free Pascal and KIM-1 version,
;                                 for Hans Otten, retro.hansotten.nl
;
; RAM     : 8K, $2000-$3FFF, and page zero from $10
; Start   : $2000, from the KIM-1 monitor on the TTY
; Terminal: 24 x 80, VT100 line drawing characters, 9600 baud advised
;           (300 baud and up works, below 2400 it is slow)
;
; Assemble: ptasm -65 -m QIXKIM.ASM QIXKIM.PAP           KIM-1 TTY
;           ptasm -65 -m -dACIA QIXKIM.ASM QIXACIA.PAP   6850 ACIA at $1620
;           (KIM-1 Simulator, Corsham KIM Clone)
;
; The line drawing characters of the VT100 are in G1, selected with SO.
; Upper case letters are the same there, so texts are in upper case and only
; digits and punctuation need SI.
;
;----------------------------------------------------------------------
; Equates
;----------------------------------------------------------------------
;
ESC     .EQU    $1B
CAN     .EQU    $18
BEL     .EQU    $07
SO      .EQU    $0E
SI      .EQU    $0F
;
; A cell of the playfield is one byte.
; Low 4 bits: the arms of the line symbol in it, 0 is no line.
;
UP      .EQU    1
LEFT    .EQU    2
RIGHT   .EQU    4
DOWN    .EQU    8
;
; High 4 bits: what it is
;
OTHER   .EQU    $00             ; free
INSIDE  .EQU    $10             ; wall around the free area
OUTSID  .EQU    $20             ; old wall, filled area or outside
CREATD  .EQU    $30             ; fence being made
SNAKE   .EQU    $40             ; the Qix
TMP     .EQU    $50             ; four marks, to fill an area
TMPN    .EQU    $60
TMPN2   .EQU    $70
TMPC    .EQU    $80
;
; Directions: 0 up, 1 left, 2 right, 3 down, $FF none
;
; Key codes
;
KNONE   .EQU    0
KFENCE  .EQU    1
KDIR    .EQU    $10             ; $10-$13: up, left, right, down
KOTHER  .EQU    $FF
;
MAXLEN  .EQU    40              ; length of the Qix
TOTAL   .EQU    1638            ; cells in the field, 21 x 78
NEEDED  .EQU    1228            ; 75 %
BONUS   .EQU    1311            ; more than 80 %
FARR    .EQU    127             ; target of the Qix far away
FARC    .EQU    160
;
; Page zero
;
; Records of things that walk along the walls:
; row, column, last row, last column
; and for the hornets: marked, count, mark row, mark column
;
YOU     .EQU    $10
SUD     .EQU    $14             ; pathfinder
EGR     .EQU    $18             ; extra hornet
CGR     .EQU    $1C             ; clockwise hornet
AGR     .EQU    $24             ; anti clockwise hornet
;
HEADR   .EQU    $2C             ; head and tail of the Qix
HEADC   .EQU    $2D
TAILR   .EQU    $2E
TAILC   .EQU    $2F
LEN     .EQU    $30
AFTR    .EQU    $31             ; where the Qix wants to go
AFTC    .EQU    $32
MVD     .EQU    $33             ; direction of the Qix
STUCK   .EQU    $34
SWAPD   .EQU    $35
LENST   .EQU    $36             ; length when it got stuck
NSRCH   .EQU    $37
NMOVES  .EQU    $38
SINCE   .EQU    $39             ; moves since stuck
;
MOVD    .EQU    $3A             ; direction of You
DIRYOU  .EQU    $3B             ; 0 clockwise, 1 anti clockwise
DIRST   .EQU    $3C             ; same, at the start of the fence
STRTR   .EQU    $3D             ; start of the fence
STRTC   .EQU    $3E
LSTRR   .EQU    $3F
LSTRC   .EQU    $40
CANCR   .EQU    $41             ; fence key pressed
CREAT   .EQU    $42             ; making a fence
XTRA    .EQU    $43             ; extra hornet is there
DIED    .EQU    $44
LIVES   .EQU    $46
LEVEL   .EQU    $47
SCORE   .EQU    $48             ; 2 bytes
AMT     .EQU    $4A             ; 2 bytes, cells filled in
HIGH    .EQU    $4C             ; 2 bytes
LASTPC  .EQU    $4E             ; previous area
SOUND   .EQU    $4F
STEPT   .EQU    $50             ; time of a step
SEED    .EQU    $51             ; 2 bytes
LIM     .EQU    $53
;
PTR     .EQU    $54             ; 2 bytes
MSG     .EQU    $56             ; 2 bytes
RSAVE   .EQU    $58
TBASE   .EQU    $59
OLDR    .EQU    $5A
OLDC    .EQU    $5B
CMPR    .EQU    $5C             ; Correct_Sym: cell to compare with
CMPC    .EQU    $5D
SYMR    .EQU    $5E             ; Correct_Sym: the cell
SYMC    .EQU    $5F
BITS    .EQU    $60
IDX     .EQU    $61
NR      .EQU    $62
NC      .EQU    $63
PROD    .EQU    $64             ; 2 bytes
QUO     .EQU    $66
MUL     .EQU    $67
TGTR    .EQU    $68             ; target for DIST
TGTC    .EQU    $69
DST     .EQU    $6A             ; 2 bytes
DST2    .EQU    $6C             ; 2 bytes
MINR    .EQU    $70
MAXR    .EQU    $71
MINC    .EQU    $72
MAXC    .EQU    $73
INBOX   .EQU    $74
WRITT   .EQU    $75
MARK    .EQU    $76             ; 2 bytes, marks to use
ANTI    .EQU    $78             ; 0 clockwise hornet, 1 the other
CLOSE   .EQU    $79             ; 2 bytes
BEST    .EQU    $7B
CNT     .EQU    $7C
WASCR   .EQU    $7D
LDZERO  .EQU    $7E
;
; Page zero of the output and the I/O section
;
ROW     .EQU    $80
COL     .EQU    $81
CHR     .EQU    $82
CURR    .EQU    $83             ; cursor of the terminal, row 0: unknown
CURC    .EQU    $84
REDO    .EQU    $96             ; draw rows 1 and 2 again
CSET    .EQU    $95             ; SO or SI, 0: unknown
SAVX    .EQU    $85
SAVY    .EQU    $86
OUTN    .EQU    $87             ; characters in OBUF
OUTI    .EQU    $88
RXIN    .EQU    $89             ; ring buffer with keys
RXOUT   .EQU    $8A
KSTATE  .EQU    $8B             ; cursor key sequence
TXB     .EQU    $8C             ; port B with PB0 = 0
TXCH    .EQU    $8D
RXCH    .EQU    $8E
SLOTS   .EQU    $8F
TXD     .EQU    $90             ; delays for one bit
RXD     .EQU    $91
HALFD   .EQU    $92
PATCHD  .EQU    $93             ; not 0: OUTCH in ROM is patched
RAWCH   .EQU    $94
;
; RAM after the program. PRGEND has to be below the first one.
;
SQL     .EQU    $34C0           ; squares of 0 to 159
SQH     .EQU    $3560
OBUF    .EQU    $3600           ; output buffer, 1 page
FIELD   .EQU    $3700           ; playfield, 25 rows of 82
RBUF    .EQU    $3F10           ; key buffer, 16
BODYR   .EQU    $3F20           ; path of the Qix, tail is first
BODYC   .EQU    $3F50
;
        .ORG    $2000
;
        JMP     START
;
;----------------------------------------------------------------------
; I/O section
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
#IFDEF ACIA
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
IOSND3  STX     OUTI
        LDA     #0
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
#ELSE
;
;----------------------------------------------------------------------
; KIM-1 TTY
;
; The KIM-1 hardware echoes what it receives to the terminal, unless
; PB0 is 0. So PB0 is made 0 as soon as a start bit comes in, and 1 again
; for the stop bit: the terminal sees a NUL and ignores it.
; When this happens in the middle of sending, the terminal gets garbage.
; A CAN ends that, and the last cell is sent again. An ESC can have become
; a line feed, that is harmless outside the small scroll region, rows 1
; and 2. REDO tells the game to draw these again.
;----------------------------------------------------------------------
;
SAD     .EQU    $1740           ; PA7 TTY in
SBD     .EQU    $1742           ; PB0 TTY out
CNTL30  .EQU    $17F2           ; bit time, measured by the monitor
OUTCH   .EQU    $1EA0
;
IOSEND  STX     SAVX
        STY     SAVY
        LDA     #0
        STA     OUTI
        LDA     PATCHD
        BNE     IOSNDP
        JSR     SYNC
IOSND1  LDX     OUTI
        CPX     OUTN
        BEQ     IOSNDX
        LDA     OBUF,X
        JSR     SENDB
        BCS     IOSND3          ; a key came in
        INC     OUTI
        BNE     IOSND1
IOSNDX  LDA     #0
        STA     OUTN
        LDX     SAVX
        LDY     SAVY
        RTS
;
IOSND3  LDX     OUTI            ; back to the last ESC
        LDA     OBUF,X
        CMP     #ESC
        BNE     IOSND4
        INC     REDO            ; it can have been a line feed
IOSND4  LDA     OBUF,X
        CMP     #ESC
        BEQ     IOSND5
        DEX
        BNE     IOSND4
IOSND5  STX     OUTI
        LDA     #CAN
        JSR     SENDB
        BCS     IOSND5
        BCC     IOSND1
;
IOSNDP  LDX     OUTI            ; patched ROM or simulator
        CPX     OUTN
        BEQ     IOSNDX
        LDA     OBUF,X
        JSR     OUTCH
        INC     OUTI
        BNE     IOSNDP
;
IOTIME  STA     TIMER
        RTS
;
IOWAIT  BIT     SAD
        BPL     IOWT2           ; start bit
        BIT     TIMER
        BPL     IOWAIT
        RTS
IOWT2   JSR     RECV
        JMP     IOWAIT
;
; Wait until the line is quiet for 9 bits, otherwise we could start to
; receive in the middle of a character
;
SYNC    LDY     #9
SYNC1   LDX     RXD
SYNC2   BIT     SAD
        BPL     SYNC
        LDA     TXB
        DEX
        BNE     SYNC2
        DEY
        BNE     SYNC1
        RTS
;
; Send A. Carry set: interrupted by a received character.
; One bit takes the same time as in the monitor: 64 + 14 * CNTL30
;
SENDB   BIT     SAD
        BPL     SENDB3
        STA     TXCH
        LDA     #10
        STA     SLOTS
        CLC                     ; start bit
SENDB1  LDA     TXB
        ADC     #0              ; next bit to PB0
        STA     SBD
        LDX     TXD
        NOP
        NOP
        BIT     SAD
        BPL     SENDB3
SENDB2  BIT     SAD             ; 14 cycles
        BPL     SENDB3
        LDA     TXB
        DEX
        BNE     SENDB2
        SEC                     ; stop bit follows
        ROR     TXCH
        DEC     SLOTS
        BNE     SENDB1
        CLC
        RTS
SENDB3  JSR     RECV
        SEC
        RTS
;
; A start bit came in: receive this character and what follows at once
;
RECV    LDA     TXB             ; no echo
        STA     SBD
        LDX     HALFD           ; to the middle of the start bit
        DEX                     ; (some time has passed already)
        BEQ     RECV0
        JSR     WAITX
RECV0   LDY     #8
RECV1   LDX     RXD
RECV2   BIT     SAD             ; 14 cycles
        NOP
        LDA     TXB
        DEX
        BNE     RECV2
        NOP
        NOP
        LDA     SAD
        ASL     A
        ROR     RXCH
        DEY
        BNE     RECV1
        LDX     HALFD
        JSR     WAITX
        LDA     TXB
        ORA     #1
        STA     SBD             ; stop bit
        LDX     HALFD
        INX
        INX
        INX
        JSR     WAITX
        LDA     SAD
        BPL     RECV5           ; no stop bit, not a character
        LDX     RXIN
        LDA     RXCH
        STA     RBUF,X
        INX
        TXA
        AND     #15
        STA     RXIN
        LDA     RXD
        ASL     A
        TAX
RECV4   BIT     SAD             ; another one within 2 bits?
        BPL     RECV
        LDA     TXB
        DEX
        BNE     RECV4
        RTS
RECV5   BIT     SAD
        BPL     RECV5
        RTS
;
WAITX   BIT     SAD             ; 14 cycles
        NOP
        LDA     TXB
        DEX
        BNE     WAITX
        RTS
;
IOINIT  LDA     SBD
        AND     #$FE
        STA     TXB
        ORA     #1
        STA     SBD
        LDX     CNTL30
        INX
        INX
        STX     TXD
        INX
        STX     RXD
        LDA     CNTL30
        LSR     A
        BNE     IOINI1
        LDA     #1
IOINI1  STA     HALFD
        LDA     OUTCH           ; STA $FE in the real ROM
        EOR     #$85
        STA     PATCHD
        BNE     IOINI3
        TAX                     ; 0
IOINI2  LDA     TREGIO,X        ; small scroll region, see above
        STA     OBUF,X
        INX
        CPX     #6
        BNE     IOINI2
        STX     OUTN
        JSR     IOSEND
IOINI3  LDA     #0
        STA     RXIN
        STA     RXOUT
        RTS
;
TREGIO  .BYTE   ESC,"[1;2r"
;
IOEXIT  JMP     MONTTY
;
#ENDIF
;
;----------------------------------------------------------------------
; End of the I/O section
;----------------------------------------------------------------------
;
; Next key, KNONE if there is none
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
        BNE     GETKEY
GETKY4  LDA     #2
        STA     KSTATE
        BNE     GETKEY
GETKY5  LDX     #11
GETKY6  CMP     KEYS,X
        BEQ     GETKY7
        DEX
        BPL     GETKY6
GETKYO  LDA     #KOTHER
        RTS
GETKY7  CPX     #8
        BCS     GETKYF
        TXA
        AND     #3
        TAX
GETKYD  TXA
        ORA     #KDIR
        RTS
GETKYF  LDA     #KFENCE
        RTS
GETKYN  LDA     #KNONE
        RTS
;
ARROWS  .TEXT   "ADCB"          ; ESC [ A: up, left, right, down
KEYS    .TEXT   "5132"          ; up, left, right, down
        .BYTE   $05,$13,$04,$18 ; control E S D X
        .BYTE   " 0",$0D,$0A    ; fence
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
; Wait A times a quarter of a second
;
PAUSE   STA     CNT
        JSR     FLUSH
PAUSE1  LDA     #244
        JSR     IOTIME
        JSR     IOWAIT
        DEC     CNT
        BNE     PAUSE1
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
        JSR     FLUSH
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
        LDA     #0
        STA     CSET
DRAWC3  LDA     CHR             ; which character set?
        LDY     #SO
        CMP     #$5F
        BCS     DRAWC5
        LDY     #SI
        CMP     #'+'
        BCC     DRAWC6
        CMP     #'@'
        BCS     DRAWC6          ; the same in both
DRAWC5  CPY     CSET
        BEQ     DRAWC6
        STY     CSET
        TYA
        JSR     PUTB
DRAWC6  LDA     CHR
        JSR     PUTB
        LDA     ROW
        LDY     COL
        INY
        CPY     #81
        BCC     DRAWC4
        LDA     #0              ; last column, cursor does not move
DRAWC4  STA     CURR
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
; Number PROD, 5 positions
;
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
;
PRMSG   STX     MSG
        STA     MSG+1
PRMSG1  LDY     #0
        JSR     PRNEXT
        BEQ     PRMSG4
        STA     ROW
        JSR     PRNEXT
        STA     COL
PRMSG2  JSR     PRNEXT
        BEQ     PRMSG1
        JSR     DRAWCH
        INC     COL
        BNE     PRMSG2
PRMSG4  RTS
;
PRNEXT  LDY     #0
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
; Cursor to a free place on the last line. A key that comes in during the
; calculations is missed, and echoed there.
;
PARK    LDX     #TPARK-TCLEAR
        BNE     CLRSC1
;
TCLEAR  .BYTE   ESC,"(B",ESC,")0",ESC,"[2J",0
TPARK   .BYTE   ESC,"[24;1H",SI,"  ",8,8,0
TRESET  .BYTE   ESC,"[r",ESC,"[2J",ESC,"[H",SI,0
;
BEEP    LDA     SOUND
        BEQ     BEEP1
        LDA     #BEL
        JMP     PUTB
BEEP1   RTS
;
; Draw what the cell of record X is
;
DRAWCL  JSR     RECCEL
        JSR     CELCHR
;
; Draw A at the position of record X
;
DRAWAT  PHA
        LDA     0,X
        STA     ROW
        LDA     1,X
        STA     COL
        PLA
        JMP     DRAWCH
;
CELCHR  TAY                     ; cell A to character
        AND     #$0F
        BNE     CELCH1
        CPY     #OUTSID
        BNE     CELCH1
        LDA     #'a'            ; filled
        RTS
CELCH1  TAY
        LDA     SYMTAB,Y
        RTS
;
DRWYOU  LDX     #YOU
        LDA     #'@'
        BNE     DRAWAT
DRWQIX  LDX     #HEADR
        LDA     #'`'
        BNE     DRAWAT
;
; VT100 characters for the arms: none, up, left, up+left, ...
;
SYMTAB  .BYTE   " xqjqmqvxxkultwn"
NORM    .BYTE   0,9,6,3,6,5,6,7,9,9,10,11,12,13,14,15
;
; Status line
;
SHOWSC  LDA     SCORE           ; area and score
        CLC
        ADC     AMT
        STA     PROD
        LDA     SCORE+1
        ADC     AMT+1
        STA     PROD+1
        LDA     #24
        STA     ROW
        LDA     #21
        STA     COL
        JSR     PRNUM
        JSR     PERCNT
        LDA     #8
;
SHOWPC  STA     COL             ; percentage QUO
        LDA     #24
        STA     ROW
        LDA     QUO
        STA     PROD
        LDA     #0
        STA     PROD+1
        JSR     PRNUM
        LDA     #'%'
        JMP     DRAWCH
;
PERCNT  LDA     AMT             ; QUO = AMT * 8 / 131
        STA     PROD
        LDA     AMT+1
        LDX     #3
PERCN1  ASL     PROD
        ROL     A
        DEX
        BNE     PERCN1
        STX     QUO
PERCN2  TAY
        LDA     PROD
        SEC
        SBC     #131
        TAX
        TYA
        SBC     #0
        BCC     PERCN3
        STX     PROD
        INC     QUO
        BNE     PERCN2
PERCN3  RTS
;
SHOWLV  LDA     #24
        STA     ROW
        LDA     #34
        STA     COL
        LDA     LIVES
        ORA     #$30
        JMP     DRAWCH
;
STATUS  LDX     #TSTAT&$FF
        LDA     #TSTAT/256
        JSR     PRMSG
        JSR     SHOWSC
        JSR     SHOWLV
        LDA     LASTPC
        STA     QUO
        LDA     #43
        JSR     SHOWPC
        LDA     LEVEL
        STA     PROD
        LDA     #0
        STA     PROD+1
        LDA     #75
        STA     COL
        LDA     #24
        STA     ROW
        JSR     PRNUM
;
SHOWHI  LDA     HIGH
        STA     PROD
        LDA     HIGH+1
        STA     PROD+1
        LDA     #24
        STA     ROW
        LDA     #60
        STA     COL
        JMP     PRNUM
;
; The whole screen
;
DRWSCR  JSR     CLRSCR
        LDA     #1
        STA     SUD
DRWSC1  LDA     #1
        STA     SUD+1
DRWSC2  LDX     #SUD
        JSR     RECCEL
        JSR     CELCHR
        CMP     #$20
        BEQ     DRWSC3
        JSR     DRAWAT
DRWSC3  INC     SUD+1
        LDA     SUD+1
        CMP     #81
        BNE     DRWSC2
        INC     SUD
        LDA     SUD
        CMP     #24
        BNE     DRWSC1
        JSR     STATUS
;
; All that moves
;
DRWALL  LDX     #CGR
        JSR     DRWHOR
        LDX     #AGR
        JSR     DRWHOR
        LDA     XTRA
        BEQ     DRWAL1
        LDX     #EGR
        JSR     DRWHOR
DRWAL1  JSR     DRWQIX
        JMP     DRWYOU
DRWHOR  LDA     #'*'
        JMP     DRAWAT
;
; Rows 1 and 2 again, spaces too
;
DRWTOP  LDA     #1
        STA     SUD
DRWTO1  LDA     #1
        STA     SUD+1
DRWTO2  LDX     #SUD
        JSR     DRAWCL
        INC     SUD+1
        LDA     SUD+1
        CMP     #81
        BNE     DRWTO2
        INC     SUD
        LDA     SUD
        CMP     #3
        BNE     DRWTO1
        BEQ     DRWALL
;
;----------------------------------------------------------------------
; Arithmetic
;----------------------------------------------------------------------
;
; A = random number 0 to A-1, A less than 120
; Seed = (61 * Seed + 10) mod 537, result = A * Seed / 537
;
RAND    STA     MUL
        LDA     SEED
        STA     PROD
        LDA     SEED+1
        STA     PROD+1
        LDX     #4
RAND1   ASL     PROD            ; 61 is 111101 in binary
        ROL     PROD+1
        CPX     #1
        BEQ     RAND2
        CLC
        LDA     PROD
        ADC     SEED
        STA     PROD
        LDA     PROD+1
        ADC     SEED+1
        STA     PROD+1
RAND2   DEX
        BNE     RAND1
        ASL     PROD
        ROL     PROD+1
        CLC
        LDA     PROD
        ADC     SEED
        STA     PROD
        LDA     PROD+1
        ADC     SEED+1
        STA     PROD+1
        CLC
        LDA     PROD
        ADC     #10
        STA     PROD
        BCC     RAND3
        INC     PROD+1
RAND3   JSR     DIV537
        LDA     PROD
        STA     SEED
        LDA     PROD+1
        STA     SEED+1
        LDA     #0
        STA     PROD
        STA     PROD+1
        LDX     #7
        ASL     MUL
RAND4   ASL     PROD
        ROL     PROD+1
        ASL     MUL
        BCC     RAND5
        CLC
        LDA     PROD
        ADC     SEED
        STA     PROD
        LDA     PROD+1
        ADC     SEED+1
        STA     PROD+1
RAND5   DEX
        BNE     RAND4
;
; PROD / 537: A = quotient, less than 128, PROD = remainder
;
DIV537  LDA     #0
        STA     QUO
        LDX     #6
DIV1    SEC
        LDA     PROD
        SBC     D537L,X
        TAY
        LDA     PROD+1
        SBC     D537H,X
        BCC     DIV2
        STA     PROD+1
        STY     PROD
DIV2    ROL     QUO
        DEX
        BPL     DIV1
        LDA     QUO
        RTS
;
D537L   .BYTE   537&$FF,1074&$FF,2148&$FF,4296&$FF,8592&$FF
        .BYTE   17184&$FF,34368&$FF
D537H   .BYTE   537/256,1074/256,2148/256,4296/256,8592/256
        .BYTE   17184/256,34368/256
;
; DST = square of the distance from row X, column Y to TGTR, TGTC
;
DIST    TYA
        SEC
        SBC     TGTC
        BCS     DIST1
        EOR     #$FF
        ADC     #1
DIST1   TAY
        TXA
        SEC
        SBC     TGTR
        BCS     DIST2
        EOR     #$FF
        ADC     #1
DIST2   TAX
        CLC
        LDA     SQL,X
        ADC     SQL,Y
        STA     DST
        LDA     SQH,X
        ADC     SQH,Y
        STA     DST+1
        RTS
;
; Make the table of squares, 0 to 159
;
MAKESQ  LDA     #0
        STA     PROD
        STA     PROD+1
        TAX
MAKSQ1  LDA     PROD            ; (X+1)*(X+1) = X*X + X + X + 1
        STA     SQL,X
        LDA     PROD+1
        STA     SQH,X
        LDY     #2
        SEC
MAKSQ2  TXA
        ADC     PROD
        STA     PROD
        LDA     PROD+1
        ADC     #0
        STA     PROD+1
        CLC
        DEY
        BNE     MAKSQ2
        INX
        CPX     #160
        BNE     MAKSQ1
        RTS
;
;----------------------------------------------------------------------
; Cells, and walking along the walls
;----------------------------------------------------------------------
;
; A = cell in row X, column Y. STA (PTR),Y changes it.
;
CELL    LDA     ROWL,X
        STA     PTR
        LDA     ROWH,X
        STA     PTR+1
        LDA     (PTR),Y
        RTS
;
; Same for the position in record X. Keeps X.
;
RECCEL  STX     RSAVE
#IFDEF ACIA
        JSR     IOPOLL
#ENDIF
        LDY     1,X
        LDA     0,X
        TAX
        LDA     ROWL,X          ; no JSR CELL, this is used most
        STA     PTR
        LDA     ROWH,X
        STA     PTR+1
        LDX     RSAVE
        LDA     (PTR),Y
        RTS
;
; Change what the cell of record X is to A, keep the arms
;
SETWAL  PHA
        JSR     RECCEL
        AND     #$0F
        STA     BITS
        PLA
        ORA     BITS
        STA     (PTR),Y
        RTS
;
WALL    JSR     RECCEL          ; what is the cell of record X
        AND     #$F0
        RTS
;
; One step of record X, clockwise or anti clockwise.
; Coming from the last position, the arms of the symbol tell where to go.
;
MOVEAC  LDA     #64
        BNE     MOVER
MOVECW  LDA     #0
MOVER   STA     TBASE
        SEC
        LDA     3,X
        SBC     1,X
        BEQ     MOVER2
        BMI     MOVER1
        LDA     #16             ; going left
        BNE     MOVER4
MOVER1  LDA     #32             ; going right
        BNE     MOVER4
MOVER2  SEC
        LDA     2,X
        SBC     0,X
        BEQ     MOVER6          ; nowhere
        BMI     MOVER3
        LDA     #0              ; going up
        BEQ     MOVER4
MOVER3  LDA     #48             ; going down
MOVER4  ORA     TBASE
        STA     TBASE
        JSR     RECCEL
        AND     #$0F
        ORA     TBASE
        TAY
        LDA     MOVTAB,Y
MOVER5  TAY
        LDA     0,X
        STA     2,X
        LDA     1,X
        STA     3,X
        TYA
;
; Move record X in direction A. Keeps X.
;
GO      CMP     #1
        BCC     GOUP
        BEQ     GOLEFT
        CMP     #3
        BCC     GORIGT
        BNE     GOX
        INC     0,X
GOX     RTS
GOUP    DEC     0,X
        RTS
GOLEFT  DEC     1,X
        RTS
GORIGT  INC     1,X
        RTS
;
MOVER6  LDA     #$FF
        BNE     MOVER5
;
; The same, but straight on at a crossing and the other way elsewhere
;
OPPCW   JSR     CROSS
        BNE     MOVEAC
        RTS
OPPAC   JSR     CROSS
        BNE     MOVECW
        RTS
;
CROSS   JSR     RECCEL
        AND     #$0F
        CMP     #$0F
        BNE     CROSS1
        JSR     AHEAD
        INX
        JSR     AHEAD
        DEX
        LDA     #0
CROSS1  RTS
;
AHEAD   LDA     0,X             ; position + (position - last)
        PHA
        ASL     A
        SEC
        SBC     2,X
        STA     0,X
        PLA
        STA     2,X
        RTS
;
; Clockwise (0) or anti clockwise step of record X, depending on A
;
MOVEA   CMP     #0
        BNE     MOVEA1
        JMP     MOVECW
MOVEA1  JMP     MOVEAC
;
; A = arms for the wall cell SYMR, SYMC: to all walls around it that have
; an arm to this cell, and to cell CMPR, CMPC
;
CORSYM  LDA     #0
        STA     BITS
        LDX     #3
CORSY1  STX     IDX
        CLC
        LDA     SYMR
        ADC     DROW,X
        STA     NR
        CLC
        LDA     SYMC
        ADC     DCOL,X
        STA     NC
        TAY
        LDX     NR
        JSR     CELL
        LDX     IDX
        PHA
        AND     #$F0
        CMP     #SNAKE
        BEQ     CORSY2
        PLA
        AND     ARMBCK,X
        BNE     CORSY3
        BEQ     CORSY4
CORSY2  PLA
CORSY4  LDA     NR
        CMP     CMPR
        BNE     CORSY5
        LDA     NC
        CMP     CMPC
        BNE     CORSY5
CORSY3  LDA     BITS
        ORA     ARMBIT,X
        STA     BITS
CORSY5  DEX
        BPL     CORSY1
        LDX     SYMR
        LDY     SYMC
        JSR     CELL            ; also sets PTR
        AND     #$0F
        LDX     BITS
        BEQ     CORSY6
        LDA     NORM,X
CORSY6  RTS
;
DROW    .BYTE   $FF,0,0,1       ; by direction
DCOL    .BYTE   0,$FF,1,0
ARMBIT  .BYTE   UP,LEFT,RIGHT,DOWN
ARMBCK  .BYTE   DOWN,RIGHT,LEFT,UP
;
;----------------------------------------------------------------------
; Hornets
;----------------------------------------------------------------------
;
HORNTS  LDA     #0
        STA     ANTI
        LDX     #CGR
        JSR     HORNET
        INC     ANTI
        LDX     #AGR
        JSR     HORNET
        LDA     XTRA
        BEQ     HORN0
        JSR     EXTRA           ; the extra one makes two steps
        BEQ     HORN0
;
EXTRA   LDX     #EGR
        JSR     DRAWCL
        LDA     DIRST
        JSR     MOVEA
        LDA     #'*'
        JSR     DRAWAT
;
HITYOU  LDA     0,X             ; record X at You?
        CMP     YOU
        BNE     HORN0
        LDA     1,X
        CMP     YOU+1
        BNE     HORN0
        LDA     #1
        STA     DIED
        LDA     #0
HORN0   RTS
;
HORNET  JSR     DRAWCL
        JSR     WALL
        CMP     #INSIDE
        BEQ     HORN1
        CMP     #CREATD
        BEQ     HORN7
        LDA     4,X             ; on an old wall
        BEQ     HORN8
        JSR     ATMARK
        BNE     HORN8
        BEQ     HORN5
;
HORN1   LDY     3,X             ; was it on an old wall?
        LDA     2,X
        STX     RSAVE
        TAX
        JSR     CELL
        LDX     RSAVE
        AND     #$F0
        CMP     #OUTSID
        BNE     HORN3
        LDA     #0
        STA     4,X
HORN7   LDA     ANTI            ; the other way
        BNE     HORN2
        JSR     OPPCW
        JMP     HORN9
HORN2   JSR     OPPAC
        JMP     HORN9
;
HORN3   LDA     4,X
        BEQ     HORN8
        LDA     5,X
        CMP     #81
        BCC     HORN4
        LDA     #0
        STA     4,X
        BEQ     HORN8
HORN4   INC     5,X
        JSR     ATMARK
        BNE     HORN8
HORN5   LDA     #0
        STA     4,X
        JSR     JUMP
        JMP     HORN9
;
HORN8   LDA     ANTI
        JSR     MOVEA
HORN9   LDA     #'*'
        JSR     DRAWAT
        JMP     HITYOU
;
ATMARK  LDA     0,X
        CMP     6,X
        BNE     ATMAR1
        LDA     1,X
        CMP     7,X
ATMAR1  RTS
;
; The hornet walks on a wall that is no longer in use.
; Bring it back to the wall around the Qix.
;
JUMP    STX     WASCR
        JSR     FINDWL
        PHP
        LDA     SUD
        CMP     SUD+2
        BNE     JUMP1
        LDA     SUD+1
        CMP     SUD+3
        BNE     JUMP1
        INC     SUD+2           ; comes from below
JUMP1   PLP
        BNE     JUMP3
JUMP2   LDX     #SUD
        JSR     WALL
        CMP     #CREATD
        BNE     JUMP3
        JSR     MOVECW
        JMP     JUMP2
JUMP3   LDX     WASCR
        LDA     ANTI
        ASL     A
        TAY                     ; 0, or 2 to exchange it with the last
        LDA     SUD,Y
        STA     0,X
        LDA     SUD+1,Y
        STA     1,X
        TYA
        EOR     #2
        TAY
        LDA     SUD,Y
        STA     2,X
        LDA     SUD+1,Y
        STA     3,X
        RTS
;
; Look up from the head of the Qix for the wall, SUD is there and the first
; step is made. Zero flag set: it is the fence.
;
FINDWL  LDX     #SUD
        LDA     HEADR
        STA     SUD
        LDA     HEADC
        STA     SUD+1
FINDW1  JSR     WALL
        CMP     #CREATD
        BEQ     FINDW2
        CMP     #INSIDE
        BEQ     FINDW2
        DEC     SUD
        BNE     FINDW1
FINDW2  CMP     #CREATD
        PHP
        LDA     SUD
        STA     SUD+2
        LDA     SUD+1
        STA     SUD+3
        JSR     RECCEL
        AND     #$0F
        CMP     #UP+LEFT
        BEQ     FINDW4
        CMP     #UP+RIGHT
        BCC     FINDW5
        CMP     #UP+LEFT+RIGHT+1
        BCS     FINDW5
        INC     SUD+1
        BNE     FINDW5
FINDW4  DEC     SUD
FINDW5  PLP
        RTS
;
;----------------------------------------------------------------------
; The Qix
;----------------------------------------------------------------------
;
MOVQIX  LDA     #0
        STA     SWAPD
        JSR     THINK
        LDA     STUCK
        BEQ     MOVQX1
        JSR     CUTTL
        JSR     THINK
        LDA     STUCK
        BEQ     MOVQX1
        JSR     CUTTL
        JSR     THINK
MOVQX1  LDA     STUCK
        ORA     SWAPD
        BEQ     MOVQX2
        RTS
MOVQX2  LDY     MVD             ; one arm to where it goes
        LDA     ARMBIT,Y
        STA     BITS
        LDX     LEN
        BEQ     MOVQX5
        LDY     #0              ; and one to where it came from
        LDA     BODYR-1,X
        CMP     HEADR
        BCC     MOVQX4
        BEQ     MOVQX3
        LDY     #3
        BNE     MOVQX4
MOVQX3  INY
        LDA     BODYC-1,X
        CMP     HEADC
        BCC     MOVQX4
        INY
MOVQX4  LDA     BITS
        ORA     ARMBIT,Y
        STA     BITS
MOVQX5  LDX     #HEADR
        JSR     RECCEL
        LDY     BITS
        LDA     NORM,Y
        ORA     #SNAKE
        LDY     HEADC
        STA     (PTR),Y
        JSR     DRAWCL
        LDA     MVD
        JSR     GO
        INC     LEN
        LDY     LEN
        LDA     HEADR
        STA     BODYR,Y
        LDA     HEADC
        STA     BODYC,Y
        JSR     DRWQIX
;
; Cut a piece of the tail, when it is too long or stuck
;
CUTTL   LDA     LEN
        BEQ     CUTTL3
        CMP     #MAXLEN
        BCS     CUTTL1
        LDA     STUCK
        BEQ     CUTTL3
CUTTL1  LDX     #TAILR
        JSR     FREE
        LDX     #0
CUTTL2  LDA     BODYR+1,X
        STA     BODYR,X
        LDA     BODYC+1,X
        STA     BODYC,X
        INX
        CPX     LEN
        BNE     CUTTL2
        DEC     LEN
        LDA     BODYR
        STA     TAILR
        LDA     BODYC
        STA     TAILC
CUTTL3  RTS
;
FREE    JSR     RECCEL          ; cell of record X is free again
        LDA     #OTHER
        STA     (PTR),Y
        LDA     #$20
        JMP     DRAWAT
;
; Head and tail change places
;
SWAP    LDA     #1
        STA     SWAPD
        LDA     #0
        STA     SINCE
        STA     STUCK
        LDA     LEN
        BEQ     SWAP3
        LDX     #HEADR
        JSR     FREE
        DEC     LEN
        LDX     #0
        LDY     LEN
SWAP1   STY     CNT
        CPX     CNT
        BCS     SWAP2
        LDA     BODYR,X
        PHA
        LDA     BODYR,Y
        STA     BODYR,X
        PLA
        STA     BODYR,Y
        LDA     BODYC,X
        PHA
        LDA     BODYC,Y
        STA     BODYC,X
        PLA
        STA     BODYC,Y
        INX
        DEY
        BPL     SWAP1
SWAP2   LDA     BODYR
        STA     TAILR
        LDA     BODYC
        STA     TAILC
        LDY     LEN
        LDA     BODYR,Y
        STA     HEADR
        LDA     BODYC,Y
        STA     HEADC
        LDX     #HEADR
        JSR     RECCEL
        LDA     #SNAKE
        STA     (PTR),Y
        JMP     DRWQIX
SWAP3   RTS
;
; Where does the Qix go: direction in MVD
;
THINK   LDA     CREAT
        BNE     THINK1
        JMP     THINK5
;
THINK1  LDA     #10             ; You make a fence
        JSR     RAND
        CLC
        ADC     #10
        CMP     NSRCH
        BCS     THINK2
        LDA     SINCE
        CMP     #16
        BCC     THINK2
        JSR     SWAP
        JMP     THINK4
;
THINK2  JSR     TOAFTR
        LDA     AFTR
        CMP     #FARR
        BEQ     THINK3          ; fence just started
        LDX     TAILR
        LDY     HEADC           ; as in the original
        JSR     DIST
        LDA     DST+1
        BNE     THNK2A
        LDA     DST
        CMP     #11
        BCC     THINK3
THNK2A  LDA     LEN
        CMP     #11
        BCC     THINK3
        LDA     SINCE
        CMP     #11
        BCC     THINK3
        ASL     DST
        ROL     DST+1
        LDA     DST
        STA     DST2
        LDA     DST+1
        STA     DST2+1
        LDX     HEADR
        LDY     HEADC
        JSR     DIST
        LDA     DST2            ; head more than 2 times further?
        CMP     DST
        LDA     DST2+1
        SBC     DST+1
        BCS     THINK3
        JSR     SWAP
THINK3  JSR     TOAFTR          ; are You closer than the target?
        LDX     HEADR
        LDY     HEADC
        JSR     DIST
        LDA     DST
        STA     DST2
        LDA     DST+1
        STA     DST2+1
        LDA     HEADR
        STA     TGTR
        LDA     HEADC
        STA     TGTC
        LDX     YOU
        LDY     YOU+1
        JSR     DIST
        LDA     DST
        CMP     DST2
        LDA     DST+1
        SBC     DST2+1
        BCS     THINK8
THINK4  LDA     #0
        STA     NSRCH
        LDA     YOU
        STA     AFTR
        LDA     YOU+1
        STA     AFTC
        JMP     THINK8
;
THINK5  LDA     #0              ; no fence, wander about
        STA     NSRCH
        LDA     #10
        JSR     RAND
        CLC
        ADC     #10
        CMP     NMOVES
        BCS     THINK6
        LDA     #21
        JSR     RAND
        STA     AFTR
        LDA     #78
        JSR     RAND
        STA     AFTC
        LDA     #0
        STA     NMOVES
        BEQ     THINK8
THINK6  INC     NMOVES
;
THINK8  LDA     STUCK
        BNE     THNK11
        LDA     #4
        JSR     RAND
        CMP     #1
        BNE     THINK9
        JSR     SGNROW
        CMP     #$FF
        BNE     THNK10
        JSR     SGNCOL
        JMP     THNK10
THINK9  JSR     SGNCOL
        CMP     #$FF
        BNE     THNK10
        JSR     SGNROW
THNK10  STA     MVD
        CMP     #$FF
        BEQ     THNK11
        TAX
        JSR     TRYDIR
        BCC     THNK12
THNK11  JSR     SEARCH
;
THNK12  LDA     MVD
        CMP     #$FF
        BNE     THNK15
        LDA     STUCK
        BNE     THNK14
        LDA     LEN             ; no way to go
        CMP     #11
        BCC     THNK13
        LDA     SINCE
        CMP     #11
        BCS     THN14A
THNK13  LDA     LEN
        STA     LENST
        LDA     #1
        STA     STUCK
        BNE     THNK16
THNK14  LDA     LEN
        CMP     #11
        BCC     THNK16
        CLC
        ADC     #10
        CMP     LENST
        BCS     THNK16
THN14A  JSR     SWAP
        JMP     THNK16
THNK15  LDA     #0
        STA     STUCK
;
THNK16  INC     SINCE
        BNE     THNK17
        DEC     SINCE
THNK17  LDX     MVD             ; does it hit the fence or You?
        CPX     #$FF
        BNE     THNK18
        LDX     #4
THNK18  JSR     NEXTC
        AND     #$F0
        CMP     #CREATD
        BEQ     THNK19
        LDA     NR
        CMP     YOU
        BNE     THNK20
        LDA     NC
        CMP     YOU+1
        BNE     THNK20
THNK19  LDA     #1
        STA     DIED
THNK20  RTS
;
TOAFTR  LDA     AFTR
        STA     TGTR
        LDA     AFTC
        STA     TGTC
        RTS
;
SGNROW  LDA     AFTR            ; A = direction to the target
        CMP     HEADR
        BEQ     SGNNO
        LDA     #0
        BCC     SGNX
        LDA     #3
SGNX    RTS
SGNCOL  LDA     AFTC
        CMP     HEADC
        BEQ     SGNNO
        LDA     #1
        BCC     SGNX
        LDA     #2
        RTS
SGNNO   LDA     #$FF
        RTS
;
; A = the cell next to the head in direction X, 4 is the head itself
;
NEXTC   CLC
        LDA     HEADR
        ADC     DROWQ,X
        STA     NR
        CLC
        LDA     HEADC
        ADC     DCOLQ,X
        STA     NC
        TAY
        LDX     NR
        JMP     CELL
;
DROWQ   .BYTE   $FF,0,0,1,0
DCOLQ   .BYTE   0,$FF,1,0,0
;
; Can the Qix go in direction X? Carry clear: yes
;
TRYDIR  JSR     NEXTC
        AND     #$F0
        BEQ     TRYDI1          ; OTHER
        CMP     #CREATD
        BNE     TRYDI2
TRYDI1  LDA     NR              ; not to the start of the fence
        CMP     STRTR
        BNE     TRYDI3
        LDA     NC
        CMP     STRTC
        BNE     TRYDI3
TRYDI2  SEC
        RTS
TRYDI3  CLC
        RTS
;
; The direction that brings the Qix closest to its target
;
SEARCH  INC     NSRCH
        BNE     SEARC0
        DEC     NSRCH
SEARC0  JSR     TOAFTR
        LDA     #$FF
        STA     MVD
        STA     CLOSE
        STA     CLOSE+1
        LDA     #3
        STA     IDX
SEARC1  LDX     IDX
        LDA     SRCHD,X
        STA     BEST
        TAX
        JSR     TRYDIR
        BCS     SEARC2
        LDX     NR
        LDY     NC
        JSR     DIST
        LDA     DST
        CMP     CLOSE
        LDA     DST+1
        SBC     CLOSE+1
        BCS     SEARC2
        LDA     DST
        STA     CLOSE
        LDA     DST+1
        STA     CLOSE+1
        LDA     BEST
        STA     MVD
SEARC2  DEC     IDX
        BPL     SEARC1
        RTS
;
SRCHD   .BYTE   0,3,1,2         ; from the end: right, left, down, up
;
;----------------------------------------------------------------------
; You
;----------------------------------------------------------------------
;
MOVYOU  LDA     YOU
        STA     OLDR
        LDA     YOU+1
        STA     OLDC
        LDA     MOVD
        LDX     #YOU
        JSR     GO
        JSR     WALL
        CMP     #OTHER
        BEQ     MVYFRE
        CMP     #SNAKE
        BEQ     MVYFRE
        CMP     #INSIDE
        BEQ     MVYIN
        CMP     #CREATD
        BNE     MVYBCK
;
        LDA     XTRA            ; into your own fence:
        BNE     MVYBCK          ; a hornet comes after You
        INC     XTRA
        LDX     #3
MVYCR1  LDA     STRTR,X
        STA     EGR,X
        DEX
        BPL     MVYCR1
        LDX     #EGR
        LDA     #'*'
        JSR     DRAWAT
;
MVYBCK  LDA     OLDR            ; not possible, stay here
        STA     YOU
        LDA     OLDC
        STA     YOU+1
        JMP     MVYEND
;
MVYFRE  LDX     CANCR           ; into the free area or the Qix
        BEQ     MVYBCK
        PHA
        LDX     CREAT
        BNE     MVYFR3
        CMP     #SNAKE
        BEQ     MVYFR1
        LDA     #255            ; start of a fence
        STA     SINCE
MVYFR1  LDA     #FARR
        STA     AFTR
        LDA     #FARC
        STA     AFTC
        LDA     OLDR
        STA     STRTR
        LDA     OLDC
        STA     STRTC
        LDA     YOU+2
        STA     LSTRR
        LDA     YOU+3
        STA     LSTRC
        LDA     DIRYOU
        STA     DIRST
        LDA     #1
        STA     CREAT
MVYFR3  PLA
        CMP     #SNAKE
        BNE     MVYFR4
        LDA     #1
        STA     DIED
MVYFR4  JSR     FENCE
        JMP     MVYLST
;
; On the wall: the fence is ready, or a step along the wall
;
MVYIN   LDA     CREAT
        BNE     MVYIN2
        JSR     VALMOV
        BNE     MVYBCK
MVYLST  LDA     OLDR
        STA     YOU+2
        LDA     OLDC
        STA     YOU+3
        JMP     MVYEND
;
MVYIN2  LDA     #0
        STA     CREAT
        STA     CANCR
        JSR     FENCE
        LDX     #SYMR
        JSR     DRAWCL
        JSR     DRWYOU
        LDA     YOU
        STA     SYMR
        LDA     YOU+1
        STA     SYMC
        JSR     CORSYM
        ORA     #CREATD
        STA     (PTR),Y
        JSR     FILLIN
        LDA     XTRA
        BEQ     MVYIN3
        LDX     #EGR
        JSR     DRAWCL
        LDA     #0
        STA     XTRA
MVYIN3  LDA     #NEEDED&$FF
        CMP     AMT
        LDA     #NEEDED/256
        SBC     AMT+1
        BCC     MVYWIN
        JSR     SHOWSC
        JMP     MVYLST
;
MVYWIN  JSR     SHOWSC          ; enough, next level
        CLC
        LDA     SCORE
        ADC     AMT
        STA     SCORE
        LDA     SCORE+1
        ADC     AMT+1
        STA     SCORE+1
        CLC
        LDA     SCORE
        ADC     AMT
        STA     SCORE
        LDA     SCORE+1
        ADC     AMT+1
        STA     SCORE+1
        SEC
        LDA     SCORE
        SBC     #NEEDED&$FF
        STA     SCORE
        LDA     SCORE+1
        SBC     #NEEDED/256
        STA     SCORE+1
        LDA     AMT
        CMP     #BONUS&$FF
        LDA     AMT+1
        SBC     #BONUS/256
        BCC     MVYWN2
        LDA     LIVES
        CMP     #9
        BCS     MVYWN2
        INC     LIVES           ; extra life
        JSR     SHOWLV
MVYWN2  JSR     PERCNT
        LDA     QUO
        STA     LASTPC
        JSR     BEEP
        LDA     #4
        JSR     PAUSE
        JSR     INISCR
;
MVYEND  LDX     #HEADR
        JSR     HITYOU
        LDX     #CGR
        JSR     HITYOU
        LDX     #AGR
        JSR     HITYOU
        LDA     OLDR
        CMP     YOU
        BNE     MVYEN1
        LDA     OLDC
        CMP     YOU+1
        BEQ     MVYEN2
MVYEN1  LDX     #OLDR
        JSR     DRAWCL
MVYEN2  JMP     DRWYOU
;
; Piece of fence at the old position, with an arm to You
;
FENCE   LDA     OLDR
        STA     SYMR
        LDA     OLDC
        STA     SYMC
        LDA     YOU
        STA     CMPR
        LDA     YOU+1
        STA     CMPC
        JSR     CORSYM
        ORA     #CREATD
        STA     (PTR),Y
        RTS
;
; Is the step from OLDR, OLDC to You along the wall? Zero flag set: yes
;
VALMOV  LDA     YOU
        CMP     YOU+2
        BNE     VALMV1
        LDA     YOU+1
        CMP     YOU+3
        BNE     VALMV1
        LDA     DIRYOU          ; back to the last position: turn round
        EOR     #1
        STA     DIRYOU
        LDA     #0
        RTS
VALMV1  LDA     OLDR
        STA     SUD
        LDA     OLDC
        STA     SUD+1
        LDA     YOU+2
        STA     SUD+2
        LDA     YOU+3
        STA     SUD+3
        LDX     #SUD
        LDA     DIRYOU
        JSR     MOVEA
        LDA     SUD
        CMP     YOU
        BNE     VALMV2
        LDA     SUD+1
        CMP     YOU+1
VALMV2  RTS
;
;----------------------------------------------------------------------
; Fill in the side where the Qix is not
;----------------------------------------------------------------------
;
FILLIN  JSR     FINDWL
        BNE     FILLI2
FILLI1  JSR     WALL            ; X is SUD
        CMP     #CREATD
        BNE     FILLI2
        JSR     MOVECW
        JMP     FILLI1
FILLI2  JSR     WALL            ; find the fence
        CMP     #CREATD
        BEQ     FILLI3
        JSR     MOVECW
        JMP     FILLI2
FILLI3  LDY     #0              ; clockwise
        LDA     SUD
        CMP     STRTR
        BNE     FILLI4
        LDA     SUD+1
        CMP     STRTC
        BEQ     FILLI5
FILLI4  INY
FILLI5  STY     DIRYOU
        JSR     OPPCW           ; to the other side of it
        LDA     #255
        STA     MINR
        STA     MINC
        LDA     #0
        STA     MAXR
        STA     MAXC
;
        LDA     #TMP            ; mark the wall
        STA     MARK
        LDA     #TMPN
        STA     MARK+1
FILLI6  JSR     WALL
        CMP     #CREATD
        BEQ     FILLI7
        JSR     MARKIT
        JSR     MOVECW
        JSR     MAXMIN
        JMP     FILLI6
;
FILLI7  LDA     #TMPC           ; mark the fence
        STA     MARK
        LDA     #TMPN2
        STA     MARK+1
FILLI8  JSR     WALL
        CMP     #CREATD
        BNE     FILLI9
        JSR     MARKIT
        JSR     MAXMIN
        JSR     MOVECW
        JMP     FILLI8
;
FILLI9  LDA     MINR
        STA     SYMR
FILL10  JSR     FILROW
        INC     SYMR
        LDA     MAXR
        CMP     SYMR
        BCS     FILL10
        LDX     #SUD
FILL11  JSR     WALL            ; the wall is now an old one
        CMP     #TMP
        BEQ     FILL12
        CMP     #TMPN
        BNE     FILL13
FILL12  LDA     #OUTSID
        JSR     SETWAL
        JSR     MOVECW
        JMP     FILL11
;
FILL13  SEC                     ; the fence is now wall
        LDA     AMT
        SBC     #2
        STA     AMT
        BCS     FILL14
        DEC     AMT+1
FILL14  JSR     WALL
        CMP     #TMPC
        BEQ     FILL15
        CMP     #CREATD
        BEQ     FILL15
        CMP     #TMPN2
        BNE     FILL16
FILL15  LDA     #INSIDE
        JSR     SETWAL
        JSR     ADDAMT
        JSR     MOVECW
        JMP     FILL14
;
FILL16  LDX     #CGR            ; tell the hornets where they were
        JSR     SETMRK
        LDX     #AGR
SETMRK  LDA     4,X
        BEQ     SETMR1
        LDA     5,X
        BEQ     SETMR2
SETMR1  LDA     #1
        STA     4,X
        LDA     2,X
        STA     6,X
        LDA     3,X
        STA     7,X
        LDA     #0
        STA     5,X
SETMR2  RTS
;
ADDAMT  INC     AMT
        BNE     ADDAM1
        INC     AMT+1
ADDAM1  RTS
;
; Mark the cell of SUD. Symbols that end a line to the left get
; the second mark, when we come to it from below or from the left.
;
MARKIT  JSR     RECCEL
        AND     #$0F
        CMP     #DOWN+LEFT
        BEQ     MARKI1
        CMP     #UP+LEFT+DOWN
        BEQ     MARKI1
        CMP     #UP+LEFT
        BNE     MARKI3
        LDA     SUD+3
        CMP     SUD+1
        BCC     MARKI2          ; from the left
        BCS     MARKI3
MARKI1  LDA     SUD
        CMP     SUD+2
        BCS     MARKI3          ; not from below
MARKI2  LDA     MARK+1
        JMP     SETWAL
MARKI3  LDA     MARK
        JMP     SETWAL
;
MAXMIN  LDA     SUD
        CMP     MAXR
        BEQ     MAXMN1
        BCC     MAXMN1
        STA     MAXR
        BCS     MAXMN2
MAXMN1  CMP     MINR
        BCS     MAXMN2
        STA     MINR
MAXMN2  LDA     SUD+1
        CMP     MAXC
        BEQ     MAXMN3
        BCC     MAXMN3
        STA     MAXC
        RTS
MAXMN3  CMP     MINC
        BCS     MAXMN4
        STA     MINC
MAXMN4  RTS
;
; Fill row SYMR, between the marks
;
FILROW  LDA     #0
        STA     INBOX
        STA     WRITT
        LDA     MINC
        STA     SYMC
FILRW1  LDX     #SYMR
        JSR     RECCEL
        CMP     #SNAKE+$10
        BCS     FILRW2
        CMP     #CREATD
        BCC     FILRW6
        CMP     #SNAKE
        BCC     FILRW2
        BCS     FILRW8
;
FILRW2  TAX                     ; a mark
        AND     #$0F
        CMP     #UP+DOWN
        BEQ     FILRW4
        CMP     #UP+RIGHT+DOWN
        BEQ     FILRW4
        CMP     #LEFT+DOWN
        BEQ     FILRW3
        CMP     #UP+LEFT
        BEQ     FILRW3
        CMP     #UP+LEFT+DOWN
        BEQ     FILRW3
        LDA     WRITT
        BEQ     FILRW5
        BNE     FILRW8
FILRW3  TXA
        AND     #$F0
        CMP     #TMPN
        BEQ     FILRW5
        CMP     #TMPN2
        BEQ     FILRW5
        BNE     FILRW8
FILRW4  LDA     INBOX
        BNE     FILRW8
FILRW5  LDA     #1
        STA     INBOX
        BNE     FILRW9
;
FILRW6  CMP     #INSIDE         ; not a mark
        BCS     FILRW8
        LDA     INBOX
        BEQ     FILRW8
        LDA     #OUTSID         ; free and inside: fill
        STA     (PTR),Y
        STA     WRITT
        JSR     ADDAMT
        LDX     #SYMR
        LDA     #'a'
        JSR     DRAWAT
        JMP     FILRW9
;
FILRW8  LDA     #0
        STA     INBOX
        STA     WRITT
FILRW9  INC     SYMC
        LDA     MAXC
        CMP     SYMC
        BCS     FILRW1
        RTS
;
;----------------------------------------------------------------------
; Lost a life
;----------------------------------------------------------------------
;
LOST    LDA     #0
        STA     DIED
        DEC     LIVES
        JSR     SHOWLV
        JSR     BEEP
        LDA     LIVES
        BNE     LOST1
        RTS
LOST1   LDA     CREAT
        BEQ     LOST9
        LDA     XTRA
        BEQ     LOST2
        LDX     #EGR
        JSR     DRAWCL
        LDA     #0
        STA     XTRA
LOST2   LDA     #1              ; erase the fence
        STA     SUD
LOST3   LDA     #1
        STA     SUD+1
LOST4   LDX     #SUD
        JSR     WALL
        CMP     #CREATD
        BNE     LOST6
        LDA     SUD
        CMP     STRTR
        BNE     LOST5
        LDA     SUD+1
        CMP     STRTC
        BEQ     LOST6
LOST5   JSR     FREE
LOST6   INC     SUD+1
        LDA     SUD+1
        CMP     #81
        BNE     LOST4
        INC     SUD
        LDA     SUD
        CMP     #24
        BNE     LOST3
        LDA     #0
        STA     CREAT
        LDX     #1              ; its start is wall again
LOST7   LDA     STRTR,X
        STA     SYMR,X
        STA     CMPR,X
        DEX
        BPL     LOST7
        JSR     CORSYM
        ORA     #INSIDE
        STA     (PTR),Y
        LDX     #SYMR
        JSR     DRAWCL
        LDX     #YOU
        JSR     DRAWCL
        LDX     #3              ; go back there
LOST8   LDA     STRTR,X
        STA     YOU,X
        DEX
        BPL     LOST8
        LDA     DIRST
        STA     DIRYOU
LOST9   JSR     DRWQIX
        JSR     DRWYOU
        LDA     #4
        JSR     PAUSE
        LDX     #CGR
        JSR     DRAWCL
        LDX     #AGR
        JSR     DRAWCL
        LDA     #0
        STA     CANCR
        LDA     #4
        STA     LIM
LOST10  JSR     HORNTS
        DEC     LIM
        BNE     LOST10
        RTS
;
;----------------------------------------------------------------------
; New level
;----------------------------------------------------------------------
;
INISCR  LDX     #INIEND-INITAB-1
INISC1  LDA     INITAB,X        ; YOU up to NMOVES
        STA     YOU,X
        DEX
        BPL     INISC1
        LDA     #0
        STA     SINCE
        STA     DIED
        STA     CREAT
        STA     CANCR
        STA     XTRA
        STA     DIRYOU
        STA     AMT
        STA     AMT+1
        LDA     #2
        STA     MOVD
        LDA     HEADR
        STA     BODYR
        LDA     HEADC
        STA     BODYC
        LDA     LEVEL
        CMP     #99
        BCS     INISC2
        INC     LEVEL
;
INISC2  LDA     #0              ; empty field, outside around it
        STA     SYMR
INISC3  LDA     #0
        STA     SYMC
INISC4  LDX     #SYMR
        JSR     RECCEL
        LDA     SYMR
        LDX     #24
        JSR     EDGE
        STA     CNT
        LDA     SYMC
        LDX     #81
        JSR     EDGE
        ORA     CNT
        LDY     SYMC
        STA     (PTR),Y
        INC     SYMC
        LDA     SYMC
        CMP     #82
        BNE     INISC4
        INC     SYMR
        LDA     SYMR
        CMP     #25
        BNE     INISC3
;
        LDX     #79             ; the wall
INISC5  LDA     #INSIDE+LEFT+RIGHT
        STA     FIELD+(82*1)+1,X
        STA     FIELD+(82*23)+1,X
        DEX
        BPL     INISC5
        LDA     #2
        STA     SYMR
INISC6  LDX     SYMR
        LDY     #1
        JSR     CELL
        LDA     #INSIDE+UP+DOWN
        STA     (PTR),Y
        LDY     #80
        STA     (PTR),Y
        INC     SYMR
        LDA     SYMR
        CMP     #23
        BNE     INISC6
        LDA     #INSIDE+RIGHT+DOWN
        STA     FIELD+(82*1)+1
        LDA     #INSIDE+LEFT+DOWN
        STA     FIELD+(82*1)+80
        LDA     #INSIDE+UP+RIGHT
        STA     FIELD+(82*23)+1
        LDA     #INSIDE+UP+LEFT
        STA     FIELD+(82*23)+80
        LDX     #HEADR
        LDA     #SNAKE
        JSR     SETWAL
        JMP     DRWSCR
;
EDGE    CMP     #0              ; A is 0 or X: outside
        BEQ     EDGE1
        STX     BITS
        CMP     BITS
        BEQ     EDGE1
        LDA     #OTHER
        RTS
EDGE1   LDA     #OUTSID
        RTS
;
INITAB  .BYTE   1,1,2,1         ; YOU
        .BYTE   0,0,0,0         ; SUD
        .BYTE   0,0,0,0         ; EGR
        .BYTE   23,40,23,41     ; CGR
        .BYTE   0,0,0,0
        .BYTE   12,80,13,80     ; AGR
        .BYTE   0,0,0,0
        .BYTE   11,40,11,40     ; head and tail
        .BYTE   0               ; LEN
        .BYTE   FARR,FARC       ; target
        .BYTE   $FF,0,0,0       ; MVD, STUCK, SWAPD, LENST
        .BYTE   0,255           ; NSRCH, NMOVES
INIEND
;
;----------------------------------------------------------------------
; Keys
;----------------------------------------------------------------------
;
GETMOV  JSR     GETKEY
        CMP     #KNONE
        BEQ     GETMV9
        CMP     #KFENCE
        BEQ     GETMV3
        CMP     #KOTHER
        BEQ     GETMV4
        AND     #3
        CMP     MOVD
        BEQ     GETMOV          ; auto repeat, next key
        STA     MOVD
GETMV9  RTS
GETMV3  STA     CANCR
        RTS
;
GETMV4  LDA     RAWCH
        AND     #$5F            ; lower case too
        CMP     #'S'
        BNE     GETMV5
        LDA     SOUND
        EOR     #1
        STA     SOUND
        JMP     BEEP
GETMV5  CMP     #'R'
        BNE     GETMV6
        JMP     DRWSCR
GETMV6  CMP     #'P'
        BNE     GETMV7
        LDX     #TPAUSE&$FF
        LDA     #TPAUSE/256
        JSR     PRMSG
        JSR     WAITKY
        JMP     STATUS
GETMV7  CMP     #'Q'
        BEQ     GETMV8
        LDX     RAWCH
        CPX     #3              ; control C
        BNE     GETMV9
GETMV8  LDX     #TQUIT&$FF
        LDA     #TQUIT/256
        JSR     PRMSG
        JSR     WAITKY
        LDA     RAWCH
        AND     #$5F
        CMP     #'Y'
        BEQ     QUIT
        JMP     STATUS
;
QUIT    LDX     #0
QUIT1   LDA     TRESET,X
        BEQ     QUIT2
        JSR     PUTB
        INX
        BNE     QUIT1
QUIT2   JSR     IOSEND
        JMP     IOEXIT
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
START1  STA     0,X             ; clear page zero, $10-$9F
        INX
        CPX     #$A0
        BNE     START1
        JSR     MAKESQ
        JSR     IOINIT
        LDA     #1
        STA     SOUND
;
HELP    JSR     FLKEYS
        JSR     CLRSCR
        LDX     #THELP&$FF
        LDA     #THELP/256
        JSR     PRMSG
        JSR     SHOWHI
HELP1   JSR     WAITKY
        LDA     RAWCH
        AND     #$5F
        LDX     #2
HELP2   CMP     SPEEDK,X
        BEQ     HELP3
        DEX
        BPL     HELP2
        CMP     #'Q'
        BEQ     QUIT
        LDX     RAWCH
        CPX     #3
        BEQ     QUIT
        BNE     HELP1
HELP3   LDA     SPEEDT,X
        STA     STEPT
;
        LDA     SEED            ; seed: less than 537
        STA     PROD
        LDA     SEED+1
        AND     #$7F
        STA     PROD+1
        JSR     DIV537
        LDA     PROD
        LDX     PROD+1
        CPX     #149/256        ; 149, 328 and 507 repeat themselves
        BNE     HELP4
        CMP     #149
        BEQ     HELP5
HELP4   CPX     #1
        BNE     HELP6
        CMP     #328&$FF
        BEQ     HELP5
        CMP     #507&$FF
        BNE     HELP6
HELP5   CLC
        ADC     #1
HELP6   STA     SEED
        STX     SEED+1
;
GAME    LDA     #0
        STA     LEVEL
        STA     SCORE
        STA     SCORE+1
        LDA     #3
        STA     LIVES
        JSR     INISCR
;
STEP    LDA     STEPT
        JSR     IOTIME
        JSR     GETMOV
        JSR     MOVYOU
        LDA     DIED
        BNE     STEP4
        JSR     MOVQIX
        JSR     HORNTS
        LDA     #4              ; extra steps on higher levels
        STA     LIM
STEP1   LDA     LEVEL
        JSR     RAND
        CMP     LIM
        BCC     STEP4
        LDA     DIED
        BNE     STEP4
        LDA     LIM
        LSR     A
        BCS     STEP2
        JSR     HORNTS
        JMP     STEP3
STEP2   JSR     MOVQIX
STEP3   INC     LIM
        LDA     LIM
        CMP     #10
        BNE     STEP1
STEP4   LDA     DIED
        BEQ     STEP5
        JSR     LOST
STEP5   LDA     REDO
        BEQ     STEP6
        LDA     #0
        STA     REDO
        JSR     DRWTOP
STEP6   JSR     PARK
        JSR     FLUSH
        JSR     IOWAIT
        LDA     LIVES
        BNE     STEP
;
        CLC                     ; game over
        LDA     SCORE
        ADC     AMT
        STA     SCORE
        LDA     SCORE+1
        ADC     AMT+1
        STA     SCORE+1
        LDX     #TOVER&$FF
        LDA     #TOVER/256
        JSR     PRMSG
        LDA     HIGH
        CMP     SCORE
        LDA     HIGH+1
        SBC     SCORE+1
        BCS     OVER1
        LDA     SCORE
        STA     HIGH
        LDA     SCORE+1
        STA     HIGH+1
        JSR     SHOWHI
        LDX     #TNEWHI&$FF
        LDA     #TNEWHI/256
        JSR     PRMSG
OVER1   LDA     #6
        JSR     PAUSE
        JSR     FLKEYS
OVER2   JSR     WAITKY
        CMP     #KFENCE
        BNE     OVER2
        JMP     HELP
;
SPEEDK  .TEXT   "EMH"
SPEEDT  .BYTE   190,127,63      ; 195, 130 and 65 milliseconds
;
;----------------------------------------------------------------------
; Texts
;----------------------------------------------------------------------
;
TSTAT   .BYTE   24,4,"AREA",0
        .BYTE   24,16,"SCORE",0
        .BYTE   24,28,"LIVES",0
        .BYTE   24,38,"LAST",0
        .BYTE   24,53,"HIGH",0
        .BYTE   24,68,"LEVEL  ",0
        .BYTE   0
;
THELP   .BYTE   2,10,"** QIX **   FOR THE KIM-1",0
        .BYTE   4,10,"FENCE IN 75% OF THE FIELD. MORE THAN 80% GIVES A LIFE.",0
        .BYTE   6,10,"` QIX      KILLS WHEN IT TOUCHES A FENCE NOT CLOSED",0
        .BYTE   7,10,"* HORNETS  FLY ALONG THE WALLS AND KILL",0
        .BYTE   9,10,"MOVE       5 UP, 2 DOWN, 1 LEFT, 3 RIGHT OR CURSOR KEYS",0
        .BYTE   10,10,"FENCE      SPACE OR 0",0
        .BYTE   11,10,"OTHER      P PAUSE, S SOUND, R REDRAW, Q QUIT",0
        .BYTE   13,10,"START      E EASY, M MEDIUM, H HARD",0
        .BYTE   24,53,"HIGH",0
        .BYTE   0
;
TPAUSE  .BYTE   24,68,"PAUSED      ",0
        .BYTE   0
TQUIT   .BYTE   24,68,"QUIT, Y OR N",0
        .BYTE   0
TOVER   .BYTE   11,30," GAME OVER, PRESS SPACE ",0
        .BYTE   0
TNEWHI  .BYTE   12,30,"   A NEW HIGH SCORE     ",0
        .BYTE   0
;
;----------------------------------------------------------------------
; Tables
;----------------------------------------------------------------------
;
; Walking along the walls: next direction, by the arms of the symbol
;
MOVTAB
; clockwise: going up, left, right, down
        .BYTE   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$00,$01,$00,$02,$02,$02,$02
        .BYTE   $FF,$FF,$FF,$FF,$FF,$00,$01,$00,$FF,$FF,$FF,$FF,$03,$00,$01,$00
        .BYTE   $FF,$FF,$FF,$00,$FF,$FF,$02,$02,$FF,$FF,$03,$03,$FF,$FF,$03,$03
        .BYTE   $FF,$FF,$FF,$01,$FF,$02,$FF,$01,$FF,$03,$FF,$01,$FF,$03,$FF,$01
; anti clockwise: going up, left, right, down
        .BYTE   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$00,$01,$01,$02,$00,$01,$01
        .BYTE   $FF,$FF,$FF,$FF,$FF,$00,$01,$01,$FF,$FF,$FF,$FF,$03,$03,$03,$03
        .BYTE   $FF,$FF,$FF,$00,$FF,$FF,$02,$00,$FF,$FF,$03,$00,$FF,$FF,$02,$00
        .BYTE   $FF,$FF,$FF,$01,$FF,$02,$FF,$02,$FF,$03,$FF,$03,$FF,$02,$FF,$02
;
; Addresses of the rows
;
ROWL
        .BYTE   (FIELD+(82*0))&$FF,(FIELD+(82*1))&$FF,(FIELD+(82*2))&$FF
        .BYTE   (FIELD+(82*3))&$FF,(FIELD+(82*4))&$FF,(FIELD+(82*5))&$FF
        .BYTE   (FIELD+(82*6))&$FF,(FIELD+(82*7))&$FF,(FIELD+(82*8))&$FF
        .BYTE   (FIELD+(82*9))&$FF,(FIELD+(82*10))&$FF,(FIELD+(82*11))&$FF
        .BYTE   (FIELD+(82*12))&$FF,(FIELD+(82*13))&$FF,(FIELD+(82*14))&$FF
        .BYTE   (FIELD+(82*15))&$FF,(FIELD+(82*16))&$FF,(FIELD+(82*17))&$FF
        .BYTE   (FIELD+(82*18))&$FF,(FIELD+(82*19))&$FF,(FIELD+(82*20))&$FF
        .BYTE   (FIELD+(82*21))&$FF,(FIELD+(82*22))&$FF,(FIELD+(82*23))&$FF
        .BYTE   (FIELD+(82*24))&$FF
ROWH
        .BYTE   (FIELD+(82*0))/256,(FIELD+(82*1))/256,(FIELD+(82*2))/256
        .BYTE   (FIELD+(82*3))/256,(FIELD+(82*4))/256,(FIELD+(82*5))/256
        .BYTE   (FIELD+(82*6))/256,(FIELD+(82*7))/256,(FIELD+(82*8))/256
        .BYTE   (FIELD+(82*9))/256,(FIELD+(82*10))/256,(FIELD+(82*11))/256
        .BYTE   (FIELD+(82*12))/256,(FIELD+(82*13))/256,(FIELD+(82*14))/256
        .BYTE   (FIELD+(82*15))/256,(FIELD+(82*16))/256,(FIELD+(82*17))/256
        .BYTE   (FIELD+(82*18))/256,(FIELD+(82*19))/256,(FIELD+(82*20))/256
        .BYTE   (FIELD+(82*21))/256,(FIELD+(82*22))/256,(FIELD+(82*23))/256
        .BYTE   (FIELD+(82*24))/256
;
PRGEND
        .END
