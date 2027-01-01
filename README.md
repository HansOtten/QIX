# QIX
QIX for the PC and QIX for KIM-1 or other 6502 machine

![screenshot](SCREENSHOT QIX.bmp)

## Origin
QIX is a very old program. This version is based upon a Pascal version (Turbo Pascal) on CP/M. Which in turn was derived from even older versions.
It is using the VT100 graphics drawing character set to paint the playing field.
The target is to conquer the playing field, avoiding the snake and the hunters chading you on the lines.

Original QIX                 : unknown  
Conversion to Turbo Pascal   : Jeff Duncan  
7/12/84   R. Bartlein        : VT100 version  
1986/1987 H. Zangger         : levels, extra life  
1-JAN-2027                   : Free Pascal and KIM-1 version,  
                               for Hans Otten, retro.hansotten.nl  

## Pascal version
A direct port of the Turbo pascal code to Freepascal.
Build with fpc qix.pas

## KIM-1/6502 version
A port to 6502 assembler, about 8K in size. 

### Two versions:
- a generic one for a system with an ACIA 6850. Easy to adapt to any serial I/O.
- a KIM-1 version, with careful working around the KIM-1s hardware echo and bitbanging. Use at least 2400 baud, otherwise it will be too slow.

 RAM     : 8K, $2000-$3FFF, and page zero from $10
 Start   : $2000, from the KIM-1 monitor on the TTY
 Terminal: 24 x 80, VT100 line drawing characters, 9600 baud advised
           (300 baud and up works, below 2400 it is slow)

 Assemble: ptasm -65 -m QIXKIM.ASM QIXKIM.PAP           KIM-1 TTY
           ptasm -65 -m -dACIA QIXKIM.ASM QIXACIA.PAP   6850 ACIA at $1620
           (KIM-1 Simulator, Corsham KIM Clone)

