# VT100 games for PC and and 6502 with an ACIA (such as 6850)

[QIX a conquer land game](#QIX)

[LADDER a jump game](#LADDER) 

# QIX
QIX for the PC and QIX for a 6502 machine with an ACIA 6850 or similar

![screenshot](SCREENSHOTQIX.bmp)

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
A direct port of the Turbo Pascal code to Freepascal.
Build with fpc qix.pas

## 6502 version
A port to 6502 assembler, about 8K in size. Needs a real serial interface, like the Motorola 6850.
Easy to adapt to any serial I/O.

 RAM     : 8K, $2000-$3FFF, and page zero from $10
 Start   : $2000, from the KIM-1 monitor on the TTY
 Terminal: 24 x 80, VT100 line drawing characters, 9600 baud advised

 Assemble:  ptasm -65 -m  QIXACIA.ASM QIXACIA.PAP     
            6850 ACIA at $1620  
            (works on KIM-1 Simulator (settings to 1 MHZ clcokspeed), Corsham KIM Clone with ACIA)

 # LADDER

 A FreePascal and 6502 assembler with ACIA 6850 remake of the classic Yahoo Software game LADDER

 See the QIX description, same method of compiling/assembling.

![screenshot](SCREENSHOTLADDER.jpg)

 

