Program Qix;

{ QIX for a VT100 / ANSI terminal, Free Pascal version.

    Original QIX                  : unknown
    Conversion to TURBO-Pascal    : Jeff Duncan
    7/12/84   R. Bartlein         : VT100, Morrow and Generic versions
    4-APR-86  H. Zangger          : cursor keys
    28-AUG-87 H. Zangger          : VAXmate version, levels, bonus life
    1-JAN-2027                    : Free Pascal, VT100 screen, English,
                                    for Hans Otten (retro.hansotten.nl)

  Compile:   fpc qix.pas          (Windows, Linux, Raspberry Pi)
  Needs  :   24 x 80 screen, VT100 line drawing characters.

  The line drawing constants below ARE the VT100 special graphics
  characters; the playfield is written with that character set selected.
  The game logic is driven off these characters, so they must all differ. }

{$MODE OBJFPC}  { Integer is 32 bits: the original overflowed 16 bits in
                  Rand and in the distance calculations of the Qix }
{$H-}
{$I-}

Uses
  {$IFDEF UNIX} BaseUnix, TermIO, {$ENDIF}
  {$IFDEF WINDOWS} Windows, {$ENDIF}
  SysUtils;

  Const
    Max_Len_snake = 40;
    Delay_const   = 65;      { milliseconds, slows the game down }
    Random_Start  = True;    { False: every game the same, as the original }
    Top_File      = 'qix.dat';

    Total_Area    = 1638;    { 21 x 78 }
    Area_Needed   = 1228;    { 75 %    }

{ VT100 control sequences }
    Esc           = #27;
    Graphics      = #27'(0';
    Alphas        = #27'(B';
    Norm_Vid      = #27'[0m';
    Bold          = #27'[1m';
    Blink         = #27'[5m';
    Rev_Vid       = #27'[7m';
    D_Wide        = #27'#6';
    S_Wide        = #27'#5';
    Cur_Off       = #27'[?25l';
    Cur_On        = #27'[?25h';

{ VT100 special graphics characters }
    Gr_Fill       = 'a';
    Gr_Vert       = 'x';
    Gr_Horz       = 'q';
    Gr_Urc        = 'k';     { upper right corner }
    Gr_Ulc        = 'l';
    Gr_Lrc        = 'j';     { lower right corner }
    Gr_Llc        = 'm';
    Gr_Cros       = 'n';
    Gr_Ttee       = 'w';     { top tee junction }
    Gr_Btee       = 'v';
    Gr_Ltee       = 't';     { left tee junction }
    Gr_Rtee       = 'u';
    Qix_Head      = '`';     { diamond }
    Outside_Sym   = '?';     { marks outside barrier, never shown }
    Blank         = ' ';
    Greebly       = '*';     { the hornets }
    You           = '@';

{ key codes returned by GetKey }
    K_None  = 0;   K_Fence = 1;   K_Down  = 2;   K_Left  = 4;
    K_Right = 6;   K_Up    = 8;   K_Quit  = 10;  K_Pause = 88;
    K_Sound = 99;  K_Other = -1;

{ raw key codes above the characters }
    R_None  = -1;  R_Up = 256;  R_Down = 257;  R_Right = 258;  R_Left = 259;

  Type
    Wall_Types     = (Inside,Outside,Created,Other,Snake,Tmp,TmpN,TmpN2,TmpCreat);
    Char_On_Screen = Record
                       Sym  : Char;
                       Wall : Wall_Types;
                     End;
    Top_List       = Record
                       Name  : String [20];
                       Datum : String [20];
                       Value : Integer;
                     End;
    Direction      = (Clockwise, AntiClockwise);
    Screen_Type    = Array [0..24, 0..81] Of Char_On_Screen;

  Var
    Top_Dat                 : Text;
    Screen                  : Screen_Type;
    Body_X, Body_Y          : Array [0..Max_Len_Snake + 1] Of Integer;
                              { path of the Qix: 0 = tail, Len_Snake = head }
    Mark_x_clock_greeb, Mark_y_clock_greeb,
    Mark_x_anti_greeb,  Mark_y_anti_greeb,
    Num_mar_clock_greeb, Num_mar_anti_greeb,
    Last_x_clock_greeb, Last_y_clock_greeb,
    Last_x_anti_greeb,  Last_y_anti_greeb,
    Clock_x_greeb, Clock_y_greeb,
    Anti_x_greeb,  Anti_y_greeb,
    Extra_x_greeb, Extra_y_greeb,
    L_extra_x_greeb, L_extra_y_greeb,
    You_X, You_Y, Lst_you_X, Lst_you_Y,
    Move_X, Move_Y, Level,
    Start_x_creat, Start_y_creat,
    L_start_x_creat, L_start_y_creat,
    Snake_x_after, Snake_y_after,
    Snake_x_head, Snake_y_head,
    Snake_x_move, Snake_y_move,
    Snake_x_tail, Snake_y_tail,
    Lives, Score, Amt_Filled_In,
    Len_Snake, Lgth_snake_when_stuck,
    Num_Snake_Searched,
    Num_Moves_After_This_Pt, Moves_since_stuck,
    Delay_Time, Difficulty,
    Seed                    : Integer;
    Old_Percent, Percent    : Real;
    Can_Create_wall,
    Moving_Extra_Greebly,
    Marked_Clock_Greeb, Marked_Anti_Greeb,
    Snake_got_stuck,
    Died, Creating_wall,
    New_Life, Sound_Ok      : Boolean;
    Dir_You,                              { direction you are moving in }
    Dir_When_Start_Creat    : Direction;  { direction before starting a fence }
    Top_Ten                 : Array [1..10] Of Top_List;

{--- Terminal: keyboard ------------------------------------------------}

  Var
    Term_Active  : Boolean = False;
    Out_Buf      : Array [1..16384] Of Char;   { a whole screen in one write }
    Pushed_Key   : Integer = K_None;
    Old_Exit     : Pointer;
  {$IFDEF UNIX}
    Old_Tio      : TermIOS;
  {$ENDIF}
  {$IFDEF WINDOWS}
    H_In, H_Out  : THandle;
    Old_In_Mode,
    Old_Out_Mode : DWord;
  {$ENDIF}

{$IFDEF UNIX}
  Function Raw_Char (Wait_Ms: Integer): Integer;  { one byte, or R_None }
  Var
    Fds : TFDSet;
    Ch  : Char;
    N   : Integer;

    Begin
      Raw_Char := R_None;
      fpFD_ZERO (Fds);
      fpFD_SET (0, Fds);
      If fpSelect (1, @Fds, Nil, Nil, Wait_Ms) > 0 Then Begin
        N := fpRead (0, Ch, 1);
        If N = 1 Then Raw_Char := Ord (Ch)
        Else If N = 0 Then Halt (1);              { terminal has gone }
      End;
    End;

  Function Raw_Key (Wait_Ms: Integer): Integer;
  Var
    C : Integer;

    Begin
      C := Raw_Char (Wait_Ms);
      If C = 27 Then Begin                        { ESC [ A  or  ESC O A }
        C := Raw_Char (100);
        If (C = Ord ('[')) Or (C = Ord ('O')) Then Begin
          Repeat
            C := Raw_Char (100);
          Until (C = R_None) Or (C >= 64);
          Case C Of
            Ord ('A') : C := R_Up;
            Ord ('B') : C := R_Down;
            Ord ('C') : C := R_Right;
            Ord ('D') : C := R_Left;
            Else        C := 0;
          End;
        End
        Else C := 0;
      End;
      Raw_Key := C;
    End;

  Procedure Key_Init;
  Var
    Tio : TermIOS;

    Begin
      TCGetAttr (0, Old_Tio);
      Tio := Old_Tio;
      Tio.c_lflag := Tio.c_lflag And Not (ICANON Or ECHO Or ISIG);
      Tio.c_iflag := Tio.c_iflag And Not (ICRNL Or INLCR);
      Tio.c_cc [VMIN]  := 1;
      Tio.c_cc [VTIME] := 0;
      TCSetAttr (0, TCSANOW, Tio);
    End;

  Procedure Key_Exit;
    Begin
      TCSetAttr (0, TCSANOW, Old_Tio);
    End;
{$ENDIF}

{$IFDEF WINDOWS}
  Function Raw_Key (Wait_Ms: Integer): Integer;
  Var
    Rec  : TInputRecord;
    N    : DWord;
    Left : Integer;

    Begin
      Raw_Key := R_None;
      Left    := Wait_Ms;
      Repeat
        N := 0;
        While PeekConsoleInputA (H_In, Rec, 1, N) And (N > 0) Do Begin
          ReadConsoleInputA (H_In, Rec, 1, N);
          If (Rec.EventType = KEY_EVENT) And Rec.Event.KeyEvent.bKeyDown Then
            Case Rec.Event.KeyEvent.wVirtualKeyCode Of
              VK_UP    : Exit (R_Up);
              VK_DOWN  : Exit (R_Down);
              VK_RIGHT : Exit (R_Right);
              VK_LEFT  : Exit (R_Left);
              Else If Rec.Event.KeyEvent.AsciiChar <> #0 Then
                     Exit (Ord (Rec.Event.KeyEvent.AsciiChar));
            End;
          N := 0;
        End;
        If Left > 0 Then Sleep (5);
        Left := Left - 5;
      Until Left < 0;
    End;

  Procedure Key_Init;
    Begin
      H_In  := GetStdHandle (STD_INPUT_HANDLE);
      H_Out := GetStdHandle (STD_OUTPUT_HANDLE);
      GetConsoleMode (H_In,  @Old_In_Mode);
      GetConsoleMode (H_Out, @Old_Out_Mode);
      SetConsoleMode (H_In, 0);
      SetConsoleMode (H_Out, 1 Or 2 Or 4);   { processed, wrap, VT sequences }
    End;

  Procedure Key_Exit;
    Begin
      SetConsoleMode (H_In,  Old_In_Mode);
      SetConsoleMode (H_Out, Old_Out_Mode);
    End;
{$ENDIF}

  Function Next_Key (Wait_Ms: Integer): Integer;
  Var
    C : Integer;

    Begin
      C := Raw_Key (Wait_Ms);
      Case C Of
        R_None               : Next_Key := K_None;
        32, 13, 10, Ord('0') : Next_Key := K_Fence;
        R_Up,    Ord ('5')   : Next_Key := K_Up;
        R_Down,  Ord ('2')   : Next_Key := K_Down;
        R_Left,  Ord ('1')   : Next_Key := K_Left;
        R_Right, Ord ('3')   : Next_Key := K_Right;
        Ord('q'), Ord('Q'), 3: Next_Key := K_Quit;    { 3 = Ctrl-C }
        Ord('p'), Ord('P')   : Next_Key := K_Pause;
        Ord('s'), Ord('S')   : Next_Key := K_Sound;
        Else                   Next_Key := K_Other;
      End;
    End;

  Function GetKey : Integer;    { does not wait; K_None if no key }
  Var
    K : Integer;

    Begin
      K := Pushed_Key;
      Pushed_Key := K_None;
      If K = K_None Then K := Next_Key (0);
      If K In [K_Down, K_Left, K_Right, K_Up] Then Begin
        { swallow auto repeat, or You lag behind the keyboard }
        Repeat
          Pushed_Key := Next_Key (0);
        Until Pushed_Key <> K;
      End;
      GetKey := K;
    End;

  Procedure Flush_Keys;
    Begin
      Pushed_Key := K_None;
      While Raw_Key (0) <> R_None Do;
    End;

{--- Terminal: screen --------------------------------------------------}

  Procedure GotoXY (Col, Row: Integer);
    Begin
      Write (Esc, '[', Row, ';', Col, 'H');
    End;

  Procedure ClrScr;
    Begin
      Write (Alphas, Norm_Vid, Esc, '[2J', Esc, '[H');
    End;

  Procedure Put_Sym (Row, Col: Integer; Ch: Char);    { was Pos }
    Begin
      GotoXY (Col, Row);
      Write (Graphics, Ch, Alphas);
    End;

  Procedure Put_Bold (Row, Col: Integer; Ch: Char);   { was FPos }
    Begin
      GotoXY (Col, Row);
      Write (Bold, Graphics, Ch, Alphas, Norm_Vid);
    End;

  Procedure Put_Text (Row, Col: Integer; Attr, S: String);
    Begin
      GotoXY (Col, Row);
      Write (Attr, S, Norm_Vid);
    End;

  Procedure Delay (Ms: Integer);
    Begin
      Flush (Output);
      Sleep (Ms);
    End;

  Procedure Beep;
    Begin
      If Sound_Ok Then Write (#7);
    End;

  Procedure Crt_Exit;
    Begin
      ExitProc := Old_Exit;
      If Term_Active Then Begin
        Term_Active := False;
        ClrScr;
        Write (Cur_On);
        Flush (Output);
        Key_Exit;
      End;
    End;

  Procedure Crt_Init;
    Begin
      Key_Init;
      Term_Active := True;
      Old_Exit    := ExitProc;
      ExitProc    := @Crt_Exit;       { also after a runtime error }
      SetTextBuf (Output, Out_Buf);
      TextRec (Output).FlushFunc := Nil;     { write only when we say so }
      Write (Esc, ')B', #15, Cur_Off);
      ClrScr;
    End;

{--- Top ten -----------------------------------------------------------}

  Procedure Wait_Return (Row, Col: Integer);
    Begin
      Put_Text (Row, Col, Rev_Vid, ' Press any key to continue ');
      Flush (Output);
      Flush_Keys;
      While Raw_Key (1000) = R_None Do;
    End;

  Procedure Read_Name (Var Name: String);
  Var
    C : Integer;

    Begin
      Name := '';
      Flush_Keys;
      Repeat
        Flush (Output);
        C := Raw_Key (1000);
        Case C Of
          8, 127  : If Length (Name) > 0 Then Begin
                      Delete (Name, Length (Name), 1);
                      Write (#8' '#8);
                    End;
          32..126 : If (Length (Name) < 20) And ((Name <> '') Or (C <> 32)) Then Begin
                      Name := Name + Chr (C);
                      Write (Chr (C));
                    End;
        End;
      Until ((C = 13) Or (C = 10)) And (Name <> '');
      Name [1] := UpCase (Name [1]);
    End;

  Procedure Load_Top_Ten;
  Var
    Count : Integer;

    Begin
      For Count := 1 To 10 Do
        With Top_Ten [Count] Do Begin
          Name  := '';
          Datum := '';
          Value := 0;
        End;
      Assign (Top_Dat, Top_File);
      Reset  (Top_Dat);
      If IoResult = 0 Then Begin
        For Count := 1 To 10 Do
          With Top_Ten [Count] Do Begin
            ReadLn (Top_Dat, Name, Value, Datum);
            If IoResult <> 0 Then Value := 0;
          End;
        Close (Top_Dat);
      End;
      If IoResult <> 0 Then;
    End;

  Procedure Save_Top_Ten;
  Var
    Count : Integer;

    Begin
      Assign  (Top_Dat, Top_File);
      ReWrite (Top_Dat);
      If IoResult = 0 Then Begin
        For Count := 1 To 10 Do
          With Top_Ten [Count] Do
            WriteLn (Top_Dat, Name:20, Value:10, Datum:20);
        Close (Top_Dat);
      End;
      If IoResult <> 0 Then;
    End;

  Procedure Disp_List (Rank: Integer; Remark: String);
  Var
    Index : Integer;

    Begin
      ClrScr;
      Put_Text (2, 41 - Length (Remark) Div 2, Bold, Remark);
      Put_Text (4, 2, Rev_Vid,
        ' QIX Top Ten    QIX Top Ten    QIX Top Ten    QIX Top Ten    QIX Top Ten      ');
      Put_Text (7, 2, Rev_Vid,
        '                          Name       Score                Date                 ');
      For Index := 1 To 10 Do
        With Top_Ten [Index] Do
          If Value > 0 Then Begin
            GotoXY (6, 8 + Index);
            If Index = Rank Then Write (Bold);
            Write (Index:2, '  ', Name:20, '  ', Value:10, Datum:20, Norm_Vid);
          End;
      Wait_Return (22, 27);
    End;

  Function Remark_For (Rank: Integer; Aborted: Boolean): String;
    Begin
      If Rank = 1           Then Remark_For := 'Congratulations, CHAMPION!'
      Else If Aborted       Then Remark_For := 'A bit too fast for you?'
      Else If Score <  100  Then Remark_For := 'Hopeless!'
      Else If Score <= 700  Then Remark_For := 'That is better!'
      Else If Score <  1000 Then Remark_For := 'Nearly a thousand!'
      Else If Score <= 1500 Then Remark_For := 'Over a thousand!'
      Else If Score <  1750 Then Remark_For := 'Slowly but surely you will learn it!'
      Else If Score <  2000 Then Remark_For := 'Nearly two thousand!'
      Else If Score <= 2500 Then Remark_For := 'It gets better all the time!'
      Else If Score <= 2850 Then Remark_For := 'How about three thousand?'
      Else If Score <  3000 Then Remark_For := 'Nearly three thousand!'
      Else If Score <= 3500 Then Remark_For := 'Practise, practise, practise, ...'
      Else If Score <  4000 Then Remark_For := 'Daily practice does it'
      Else If Score <= 4500 Then Remark_For := 'Super, over four thousand!'
      Else If Score <  5000 Then Remark_For := 'You have been practising in secret!'
      Else If Score <  6000 Then Remark_For := 'Top class!'
      Else                       Remark_For := 'Man, oh man!';
    End;

  Procedure Top_Proc (Aborted: Boolean);   (* maintain top ten scorers list *)
  Var
    Count, Index : Integer;
    Temp_Name    : String;

    Begin
      If Score > Top_Ten [10].Value Then Begin
        ClrScr;
        Put_Text (10, 10, Bold, 'You made the top ten!');
        Put_Text (12, 10, '', 'Please give me your name:  ');
        Write (Cur_On);
        Read_Name (Temp_Name);
        Write (Cur_Off);
        Count := 1;
        While Score <= Top_Ten [Count].Value Do Count := Count + 1;
        For Index := 9 DownTo Count Do Top_Ten [Index + 1] := Top_Ten [Index];
        With Top_Ten [Count] Do Begin
          Name  := Temp_Name;
          Datum := FormatDateTime ('yyyy"-"mm"-"dd', Now);
          Value := Score;
        End;
        Save_Top_Ten;
        Disp_List (Count, Remark_For (Count, Aborted));
      End
      Else If Not Aborted Then
        Disp_List (0, 'Sorry, not enough for the top ten this time!');
    End;  (* Top_Proc *)

{--- Playfield ---------------------------------------------------------}

  Procedure Show_Sound;
    Begin
      If Sound_Ok Then Put_Text (24, 71, '', 'Sound on ')
                  Else Put_Text (24, 71, '', 'Sound off');
    End;

  Procedure Show_Lives;
    Begin
      GotoXY (40, 24);
      Write (Bold, Lives:2, Norm_Vid);
    End;

  Procedure Show_Score;
    Begin
      Percent := (Amt_Filled_In / Total_Area) * 100;
      GotoXY ( 8, 24);  Write (Bold, Percent:6:2, '%');
      GotoXY (25, 24);  Write ((Score + Amt_Filled_In):6, Norm_Vid);
    End;

  Procedure Draw_Screen;
  Var
    X, Y : Integer;

    Begin
      ClrScr;
      Write (Graphics);
      For X := 1 To 23 Do Begin
        GotoXY (1, X);
        If (X = 1) Or (X = 23) Then
          For Y := 1 To 80 Do Write (Screen [X,Y].Sym)
        Else Begin
          Write (Screen [X,1].Sym);
          GotoXY (80, X);
          Write (Screen [X,80].Sym);
        End;
      End;
      Write (Alphas);
      Put_Text (24,  2, '', 'Area:');
      Put_Text (24, 18, '', 'Score:');
      Put_Text (24, 33, '', 'Lives:');
      Put_Text (24, 44, '', 'Previous area:');
      Write (Old_Percent:6:2, '%');
      Show_Score;
      Show_Lives;
      Show_Sound;
      Put_Bold (Snake_X_Head, Snake_Y_Head, Qix_Head);
      Put_Bold (You_X, You_Y, You);
    End  {Draw_Screen};

  Function Rand (X: Integer): Integer;
    Begin
      Seed := (61 * Seed + 10) Mod 537;
      Rand := (X * Seed) Div 537;
    End;  (* Rand *)

Function Sym_For (Count: Integer): Char;
{ Arms of the symbol: 1 = up, 2 = left, 4 = right, 8 = down }
Begin
  Case Count Of
     1,8,9  : Sym_For := gr_vert;
     3      : Sym_For := gr_lrc;
     5      : Sym_For := gr_llc;
     7      : Sym_For := gr_btee;
     10     : Sym_For := gr_urc;
     11     : Sym_For := gr_rtee;
     12     : Sym_For := gr_ulc;
     13     : Sym_For := gr_ltee;
     14     : Sym_For := gr_ttee;
     15     : Sym_For := gr_cros;
     Else     Sym_For := gr_horz;         { 2,4,6 }
  End;
End  {Sym_For};

Function Correct_Sym (X,Y,Compare_X,Compare_Y:Integer):Char;
Var
  Count: Integer;

  Function Is_Wall (PX,PY: Integer): Boolean;
  { In the original a fence also joined with the Qix when they touched. That
    gave it a wrong symbol, and walking along that fence could go on forever. }
  Begin
    Is_Wall := Screen [PX,PY].Wall <> Snake;
  End;

Begin
  Correct_Sym := Screen [X,Y].Sym;
  Count := 0;
  If Is_Wall (X-1,y) And (Screen [X-1,y].Sym In [gr_ulc,gr_ttee,gr_urc,gr_ltee,gr_cros,gr_rtee,gr_vert])
  Then Count := Count + 1
  Else If (X - 1 = Compare_X) And (Y = Compare_Y)
         Then Count := Count + 1;
  If Is_Wall (x,Y-1) And (Screen [x,Y-1].Sym In [gr_ulc,gr_ttee,gr_ltee,gr_cros,gr_llc,gr_btee,gr_horz])
  Then Count := Count + 2
  Else If (X = Compare_X) And (Y - 1 = Compare_Y)
         Then Count := Count + 2;
  If Is_Wall (X,Y+1) And (Screen [X,Y+1].Sym In [gr_ttee,gr_cros,gr_btee,gr_urc,gr_rtee,gr_lrc,gr_horz])
  Then Count := Count + 4
  Else If (X = Compare_X) And (Y + 1 = Compare_Y)
         Then Count := Count + 4;
  If Is_Wall (X+1,Y) And (Screen [X+1,Y].Sym In [gr_ltee,gr_cros,gr_rtee,gr_llc,gr_btee,gr_lrc,gr_vert])
  Then Count := Count + 8
  Else If (X + 1 = Compare_X) And (Y = Compare_Y)
         Then Count := Count + 8;
  If Count > 0 Then Correct_Sym := Sym_For (Count);
End  {Correct_Sym};

{ The VAXmate version had the right wall in column 79. Here it is back in
  column 80, so the field is 21 x 78 = 1638 again, the 100 % of the score. }
Procedure Ini_Screen;
  Var
    X,Y : Integer;

   Begin
     New_Life := True;
     Died      := False;
     Level     := Level + 1;
     For X := 0 To 24 Do
        For Y := 0 To 81 Do Begin
          Screen [X,Y].Sym  := Blank;
          Screen [X,Y].Wall := Other;
        End;
     For Y := 0 To 81 Do Begin
         Screen [ 0,Y].Sym  := Outside_Sym;
         Screen [ 0,Y].Wall := Outside;
         Screen [24,Y].Sym  := Outside_Sym;
         Screen [24,Y].Wall := Outside;
     End;
     For X := 0 To 24 Do Begin
         Screen [X, 0].Sym  := Outside_Sym;
         Screen [X, 0].Wall := Outside;
         Screen [X,81].Sym  := Outside_Sym;
         Screen [X,81].Wall := Outside;
       End;
    For Y := 1 To 80 Do Begin
        Screen [ 1,Y].Sym   := Gr_Horz;
        Screen [ 1,Y].Wall  := Inside;
        Screen [23,Y].Sym   := Gr_Horz;
        Screen [23,Y].Wall  := Inside;
      End;
    For X := 1 to 23 Do Begin
        Screen [X, 1].Sym   := Gr_Vert;
        Screen [X, 1].Wall  := Inside;
        Screen [X,80].Sym   := Gr_Vert;
        Screen [X,80].Wall  := Inside;
    End;
    Screen [ 1, 1].Sym  := Gr_Ulc;
    Screen [ 1, 1].Wall := Inside;
    Screen [ 1,80].Sym  := Gr_Urc;
    Screen [ 1,80].Wall := Inside;
    Screen [23, 1].Sym  := Gr_Llc;
    Screen [23, 1].Wall := Inside;
    Screen [23,80].Sym  := Gr_Lrc;
    Screen [23,80].Wall := Inside;
    You_X  := 1;
    You_Y  := 1;
    Move_X := 0;
    Move_Y := 1;
    Lst_You_X := 2;
    Lst_You_Y := 1;
    Dir_You := Clockwise;
    Snake_X_Head := 11;
    Snake_Y_Head := 40;
    Snake_X_Tail := Snake_X_Head;
    Snake_Y_Tail := Snake_Y_Head;
    Moves_since_stuck := 0;
    Screen [Snake_X_Head,Snake_Y_Head].Sym  := Qix_Head;
    Screen [Snake_X_Head,Snake_Y_Head].Wall := Snake;
    Len_Snake     := 0;
    Body_X [0]    := Snake_X_Head;
    Body_Y [0]    := Snake_Y_Head;
    Amt_Filled_In := 0;
    Moving_Extra_Greebly := False;
    Snake_got_stuck := False;
    Snake_X_move  := 0;
    Snake_Y_move  := -1;
    Creating_Wall := false;
    Can_Create_Wall := False;
    Clock_X_Greeb := 23;             { initial position of Greeblies }
    Clock_Y_Greeb := 40;
    Last_X_Clock_Greeb := Clock_X_Greeb;
    Last_Y_Clock_Greeb := Clock_Y_Greeb + 1;
    Anti_X_Greeb := 12;
    Anti_Y_Greeb := 80;
    Last_X_Anti_Greeb  := Anti_X_Greeb + 1;
    Last_Y_Anti_Greeb  := Anti_Y_Greeb;
    Marked_Anti_Greeb  := False;
    Marked_Clock_Greeb := False;
    Mark_X_Anti_Greeb  := 0;
    Mark_Y_Anti_Greeb  := 0;
    Mark_X_Clock_Greeb := 0;
    Mark_Y_Clock_Greeb := 0;
    Num_Moves_After_This_Pt := 9999;
    Draw_Screen;
 End   {Ini_Screen};

  Procedure Ini_Game;
    Begin
      Level := 0;
      Lives := 3;
      Score := 0;
      Ini_Screen;
    End;  (* Ini_game *)

  Procedure Initialise;
    Begin
      Seed := 411;
      If Random_Start Then Seed := Trunc (Frac (Now) * 86400) Mod 537;
      If Seed Mod 179 = 149 Then Seed := Seed + 1;   { or Rand repeats after 3 }
      Old_Percent := 0;
      Load_Top_Ten;
      Disp_List (0, '');
      Ini_Game;
    End; (* Initialise *)


{--- Walking along the walls ------------------------------------------}

Procedure Move_Anti_Clockwise(Var X,Y,Last_X,Last_Y:integer);
Var Tmp_X,Tmp_Y : Integer;
   Begin
   Tmp_X := X;
   Tmp_Y := Y;
   Case ( Last_Y-Y) Of
      1 : Case  Screen[X,Y].Sym Of
            gr_ulc  : X := X + 1;
            gr_ttee : X := X + 1;
            gr_ltee : X := X + 1;
            gr_cros : X := X + 1;
            gr_llc  : X := X - 1;
            gr_btee : Y := Y - 1;
            gr_horz : Y := Y - 1;
             end;
      0 : Case (Last_X-X) Of
            1 : Case Screen[X,y].Sym Of
                  gr_ulc  : Y := Y + 1;
                  gr_ttee : Y := Y - 1;
                  gr_urc  : Y := Y - 1;
                  gr_ltee : X := X - 1;
                  gr_cros : Y := Y - 1;
                  gr_rtee : Y := Y - 1;
                  gr_vert : X := X - 1;
                   end;
            0 : ;
           -1 : Case Screen[X,y].Sym Of
                  gr_ltee : Y := Y + 1;
                  gr_cros : Y := Y + 1;
                  gr_rtee : X := X + 1;
                  gr_llc  : Y := Y + 1;
                  gr_btee : Y := Y + 1;
                  gr_lrc  : Y := Y - 1;
                  gr_vert : X := X + 1;
                   end;
           end;
     -1 : Case Screen[X,Y].Sym Of
            gr_ttee : Y := Y + 1;
            gr_urc  : X := X + 1;
            gr_cros : X := X - 1;
            gr_rtee : X := X - 1;
            gr_btee : X := X - 1;
            gr_lrc  : X := X - 1;
            gr_horz : Y := Y + 1;
             end;
      End { case };
   last_X := Tmp_X;
   last_Y := Tmp_Y;
   end { Move_Anti_Clockwise};

Procedure Move_Clockwise(Var X,Y,Last_X,Last_Y:Integer);
Var Tmp_X,Tmp_Y : Integer;
   Begin
   Tmp_X := X;
   Tmp_Y := Y;
   Case ( Last_Y-Y) Of
      1 : Case  Screen[X,Y].Sym Of
            gr_ulc : X := X + 1;
            gr_ttee : Y := Y - 1;
            gr_ltee : X := X - 1;
            gr_cros : X := X - 1;
            gr_llc  : X := X - 1;
            gr_btee : X := X - 1;
            gr_horz : Y := Y - 1;
             end;
      0 : Case (Last_X-X) Of
            1 : Case Screen[X,y].Sym Of
                  gr_ulc  : Y := Y + 1;
                  gr_ttee : Y := Y + 1;
                  gr_urc  : Y := Y - 1;
                  gr_ltee : Y := Y + 1;
                  gr_cros : Y := Y + 1;
                  gr_rtee : X := X - 1;
                  gr_vert : X := X - 1;
                   end;
            0 : ;
           -1 : Case Screen[X,y].Sym Of
                  gr_ltee : X := X + 1;
                  gr_cros : Y := Y - 1;
                  gr_rtee : Y := Y - 1;
                  gr_llc  : Y := Y + 1;
                  gr_btee : Y := Y - 1;
                  gr_lrc  : Y := Y - 1;
                  gr_vert : X := X + 1;
                   end;
           end;
     -1 : Case Screen[X,Y].Sym Of
            gr_ttee : X := X + 1;
            gr_urc  : X := X + 1;
            gr_cros : X := X + 1;
            gr_rtee : X := X + 1;
            gr_btee : Y := Y + 1;
            gr_lrc  : X := X - 1;
            gr_horz : Y := Y + 1;
             end;
      End { case };
   Last_X := Tmp_X;
   Last_Y := Tmp_Y;
   end { Move_Clockwise};

Procedure mov_opp_Anti_Clockwise(Var X,Y,Last_X,Last_Y : Integer);
Var Tmp_X,Tmp_Y : Integer;
   Begin
   If Screen[X,y].Sym = gr_cros
   Then Begin
        Tmp_X  := X;
        Tmp_Y  := Y;
        Y      := Y + (Y-Last_Y);
        X      := X + (X-Last_X);
        Last_X := Tmp_X;
        Last_Y := Tmp_Y;
        end
   else Move_Clockwise(X,Y,Last_X,Last_Y);
   end{mov_opp_Anti_Clockwise};

Procedure mov_opp_Clockwise(Var X,Y,Last_X,Last_Y : Integer);
Var Tmp_X,Tmp_Y : Integer;
   Begin
   If Screen[X,y].Sym = gr_cros
   Then Begin
        Tmp_X  := X;
        Tmp_Y  := Y;
        Y      := Y + (Y-Last_Y);
        X      := X + (X-Last_X);
        Last_X := Tmp_X;
        Last_Y := Tmp_Y;
        end
   Else Move_anti_Clockwise(X,Y,Last_X,Last_Y);
End   {mov_opp_Clockwise};

{--- Hornets ----------------------------------------------------------}

Procedure Move_Greeblys;
Var Tmp : Integer;

Procedure Jump_Greeb(Var Sudo_X,Sudo_Y,LSudo_X,LSudo_Y : Integer);
  Begin
    Sudo_X := snake_x_head;
    Sudo_Y := snake_y_head;
    While Not ( Screen[Sudo_X,Sudo_Y].Wall In [Created,Inside])
    Do Sudo_X := Sudo_X - 1;
    If Screen[Sudo_X,Sudo_Y].Wall = Created Then Begin
      LSudo_X := Sudo_X;
      LSudo_Y := Sudo_Y;
      Case Screen[Sudo_X,Sudo_Y].Sym Of
        gr_llc ,
        gr_btee ,
        gr_horz : Sudo_Y := Sudo_Y + 1;
        gr_lrc  : Sudo_X := Sudo_X - 1;
      Else  Begin
        LSudo_X := Sudo_X + 1;
        LSudo_Y := Sudo_Y;
        End
      End { CAse };
      While Screen[Sudo_X,Sudo_Y].Wall = Created
      Do Move_Clockwise(Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
    End
    Else Begin
      LSudo_X := Sudo_X;
      LSudo_Y := Sudo_Y;
      Case Screen[Sudo_X,Sudo_Y].Sym Of
        gr_llc ,
        gr_btee ,
        gr_horz : Sudo_Y := Sudo_Y + 1;
        gr_lrc  : Sudo_X := Sudo_X - 1;
        Else  Begin
          LSudo_X := Sudo_X + 1;
          LSudo_Y := Sudo_Y;
          End
        End { Case };
      End;
    End  {Jump_Greep};

   Begin
   {Move_Clockwise_wise_one}
     Put_Sym (clock_x_greeb,clock_y_greeb,Screen[clock_x_greeb,clock_y_greeb].Sym);
     If Screen[clock_x_greeb,clock_y_greeb].Wall = Inside Then  Begin
       If Screen[last_x_clock_greeb,last_y_clock_greeb].Wall = Outside Then Begin
         Marked_Clock_Greeb := False;
         mov_opp_Clockwise(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb)
       End
       Else Begin
         If Marked_Clock_Greeb Then Begin
           If num_mar_clock_greeb > 80 Then Begin
             Marked_Clock_Greeb := False;
             Move_Clockwise(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb);
           End
           Else Begin
             num_mar_clock_greeb := num_mar_clock_greeb + 1;
             If ( clock_x_greeb = mark_x_clock_greeb ) and ( clock_y_greeb = mark_y_clock_greeb ) Then Begin
               Marked_Clock_Greeb := False;
               Jump_Greeb(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb)
             End
             Else Move_Clockwise(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb);
           End
         End
         Else Move_Clockwise(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb);
         End
       End
     Else  If Screen[clock_x_greeb,clock_y_greeb].Wall = Created
       Then mov_opp_Clockwise(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb)
       Else Begin
         If Marked_Clock_Greeb Then Begin
           If ( clock_x_greeb = mark_x_clock_greeb ) And ( clock_y_greeb = mark_y_clock_greeb) Then Begin
             Marked_Clock_Greeb := False;
             Jump_Greeb(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb)
           End
           Else Move_Clockwise(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb)
         End
         Else Move_Clockwise(clock_x_greeb,clock_y_greeb,last_x_clock_greeb,last_y_clock_greeb);
       End;
       Put_Bold (clock_x_greeb, clock_y_greeb, Greebly);
       If (You_X=clock_x_greeb) and (You_Y=clock_y_greeb) Then Died := True;
{Move AntiClockwise One }
       Put_Sym (anti_x_greeb,anti_y_greeb,Screen[anti_x_greeb,anti_y_greeb].Sym);
       If Screen[anti_x_greeb,anti_y_greeb].Wall = Inside Then  Begin
         If Screen[last_x_anti_greeb,last_y_anti_greeb].Wall = Outside Then Begin
           Marked_Anti_Greeb := False;
           Mov_opp_Anti_Clockwise(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb)
         End
         Else If Marked_Anti_Greeb Then Begin
           If Num_mar_anti_greeb > 80 Then Begin
             Marked_Anti_Greeb := False;
             Move_Anti_Clockwise(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb)
           End
           Else Begin
             Num_mar_anti_greeb := Num_mar_anti_greeb + 1;
             If ( anti_x_greeb = mark_x_anti_greeb ) and ( anti_y_greeb = mark_y_anti_greeb )
               Then Begin
               Marked_Anti_Greeb := False;
               Jump_Greeb(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb);
               Tmp := anti_x_greeb;
               anti_x_greeb := last_x_anti_greeb;
               last_x_anti_greeb := Tmp;
               Tmp := anti_y_greeb;
               anti_y_greeb := last_y_anti_greeb;
               last_y_anti_greeb := Tmp;
             End
             Else Move_Anti_Clockwise(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb)
           End
         End
         Else Move_Anti_Clockwise(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb)
       End
       Else if screen[anti_x_greeb,anti_y_greeb].wall = created
         then mov_opp_Anti_Clockwise(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb)
       Else Begin
         If Marked_Anti_Greeb
           Then Begin
           if ( anti_x_greeb = mark_x_anti_greeb ) And ( anti_y_greeb = mark_y_anti_greeb)
           Then Begin
             Marked_Anti_Greeb := False;
             Jump_Greeb(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb);
             Tmp := anti_x_greeb;
             anti_x_greeb := last_x_anti_greeb;
             last_x_anti_greeb := Tmp;
             Tmp := anti_y_greeb;
             anti_y_greeb := last_y_anti_greeb;
             last_y_anti_greeb := Tmp;
           End
           Else Move_Anti_Clockwise(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb);
         End
         Else Move_Anti_Clockwise(anti_x_greeb,anti_y_greeb,last_x_anti_greeb,last_y_anti_greeb);
       End;
       Put_Bold (anti_x_greeb, anti_y_greeb, Greebly);
       If (You_X=anti_x_greeb) and (You_Y=anti_y_greeb) Then Died := True;
       If Moving_Extra_Greebly Then Begin
         Put_Sym (extra_x_greeb,extra_y_greeb,Screen[extra_x_greeb,extra_y_greeb].Sym);
         If Dir_When_Start_Creat = Clockwise
           Then Move_ClockWise(extra_x_greeb,extra_y_greeb,l_extra_x_greeb,l_extra_y_greeb)
           Else Move_Anti_ClockWise(extra_x_greeb,extra_y_greeb,l_extra_x_greeb,l_extra_y_greeb);
         Put_Bold (extra_x_greeb, extra_y_greeb, Greebly);
         If (You_X=extra_x_greeb) And (You_Y=extra_y_greeb)
           Then Died := True
           Else Begin
             Put_Sym (extra_x_greeb,extra_y_greeb,Screen[extra_x_greeb,extra_y_greeb].Sym);
             If Dir_When_Start_Creat = Clockwise
               Then Move_ClockWise(extra_x_greeb,extra_y_greeb,l_extra_x_greeb,l_extra_y_greeb)
               Else Move_Anti_ClockWise(extra_x_greeb,extra_y_greeb,l_extra_x_greeb,l_extra_y_greeb);
             Put_Bold (extra_x_greeb, extra_y_greeb, Greebly);
             If (You_X=extra_x_greeb) And (You_Y =extra_y_greeb) Then Died := True;
         End;
       End;
     End {Move_Greeblys};

{--- Qix --------------------------------------------------------------}

Procedure Move_Snake;
Var
    Swaped_head : Boolean;
    Arms,
    dist_to_tail : Integer;

    Function Arm (DX,DY: Integer): Integer;     { see Sym_For }
      Begin
        If      DX < 0 Then Arm := 1
        Else If DY < 0 Then Arm := 2
        Else If DY > 0 Then Arm := 4
        Else                Arm := 8;
      End;

    Procedure Get_Move_For_Snake ;

        Procedure Swap_snake_head_And_Tail;
        Var I, T : Integer;

          Begin
            Swaped_Head := True;
            Moves_since_stuck := 0;
            Snake_Got_stuck := False;
            If Len_Snake < 1 Then Exit;
            { the head goes, the cell next to it becomes the tail }
            Screen[snake_x_head,snake_y_head].Wall := Other;
            Screen[snake_x_head,snake_y_head].Sym  := Blank;
            Put_Sym (snake_x_head,snake_y_head,Blank);
            Len_Snake := Len_Snake - 1;
            For I := 0 To (Len_Snake - 1) Div 2 Do Begin
              T := Body_X [I];
              Body_X [I] := Body_X [Len_Snake - I];
              Body_X [Len_Snake - I] := T;
              T := Body_Y [I];
              Body_Y [I] := Body_Y [Len_Snake - I];
              Body_Y [Len_Snake - I] := T;
            End;
            snake_x_tail := Body_X [0];
            snake_y_tail := Body_Y [0];
            snake_x_head := Body_X [Len_Snake];
            snake_y_head := Body_Y [Len_Snake];
            Screen [snake_x_head,snake_y_head].Sym  := Blank;
            Screen [snake_x_head,snake_y_head].Wall := Snake;
            Put_Bold (snake_x_head, snake_y_head, Qix_Head);
          End{Swap_Snake_Head_And_tail};

         Function Sgn (X:Integer):Integer;
            Begin
            If X > 0
            Then Sgn := 1
            Else If X < 0
                 Then Sgn := -1
                 Else Sgn := 0;
            End{Sgn};

         Procedure Search_For_Move;
         Var X,Y,XX,Dist,Closest : Integer;

           Begin
             Num_Snake_Searched := Num_Snake_Searched  + 1;
             snake_x_move := 0;
             snake_y_move := 0;
             X := 0;
             Y := 0;

             Closest := MaxInt;
             For Xx := 1 To 4
             do Begin
                Case Xx of
                   1 : Y := 1;
                   2 : Y := -1;
                   3 : Begin
                         Y := 0;
                         X := 1;
                       End;
                   4 : X := -1 ;
                   End;
                Dist :=sqr (( (snake_x_head + X ) - snake_x_after) )
                     + sqr (( (snake_y_head + Y ) - snake_y_after) );
                If Dist < Closest
                Then If ((X + Y ) <> 0 )
                     And
            (Screen[snake_x_head+X,snake_y_head+Y].wall in [Created,Other] )
                     And
            (Not ((snake_x_head+X = start_x_creat )
                     And (snake_y_head+Y = start_y_creat)))
                     Then Begin
                          snake_x_move := X;
                          snake_y_move := Y;
                          Closest := Dist;
                          End;
                End;
             End{Search_for_Move};

          Begin
          If Creating_wall
          Then Begin
               If  (Num_Snake_Searched  > (10 + Rand (10)))
               And (Moves_Since_stuck > 15 )
               Then Begin
                    Num_Snake_Searched := 0;
                    Swap_Snake_Head_And_Tail;
                    snake_x_after := You_X;
                    snake_y_after := You_Y;
                    End
               Else Begin
                    dist_to_tail :=sqr (snake_x_tail - snake_x_after )
                                   + sqr (snake_y_head - snake_y_after );
                    If (sqr (snake_x_head - snake_x_after) +
                        sqr (snake_y_head - snake_y_after)) > (dist_to_tail*2)
                    Then If (Moves_since_Stuck > 10 )
                         And (Len_snake > 10 )
                         And (dist_to_tail > 10 )
                         Then Swap_Snake_Head_And_Tail;
                    If (sqr (You_X - snake_x_head )
                      + sqr (You_Y - snake_y_head) ) <
                       (sqr (snake_x_head - snake_x_after )
                      + sqr (snake_y_head - snake_y_after ) )
                    Then Begin
                         Num_Snake_Searched := 0;
                         snake_x_after := You_X;
                         snake_y_after := You_Y;
                         End;
                    End;
               End
          Else Begin
               Num_Snake_Searched := 0;
               If Num_Moves_After_This_Pt > (10 + Rand (10))
               Then Begin
                    snake_x_after :=  Rand (21);
                    snake_y_after :=  Rand (78);
                    Num_Moves_After_This_Pt := 0;
                    End
               Else Num_Moves_After_This_Pt := Num_Moves_After_This_Pt  + 1;
               End;
          If Not Snake_Got_Stuck
          Then Begin
               snake_x_move := 0;
               snake_y_move := 0;
               If Rand (4) = 1 then Begin
                    snake_x_move := Sgn (snake_x_after - snake_x_head);
                    If snake_x_move = 0
                    Then snake_y_move := Sgn (snake_y_after - snake_y_head);
                    End
               Else Begin
                    snake_y_move := Sgn (snake_y_after - snake_y_head);
                    If snake_y_move = 0
                    Then snake_x_move := Sgn (snake_x_after - snake_x_head);
                    End;
               If ((snake_x_move + snake_y_move ) = 0 )
               or
         (Not (Screen[snake_x_head+snake_x_move,snake_y_head+snake_y_move].wall in [Created,Other] ))
               or
         ((snake_x_head+snake_x_move = start_x_creat ) And (snake_y_head+snake_y_move = start_y_creat))
               Then Search_For_Move;
               End
          Else search_for_move;
          If (snake_x_move = 0 ) And (snake_y_move = 0 )
          Then  Begin
                If Not Snake_got_stuck Then Begin
                     If (Moves_since_stuck > 10 ) And (Len_snake > 10 )
                     Then Begin
                          Swap_snake_Head_And_Tail
                          End
                     Else Begin
                          lgth_snake_when_stuck  := Len_snake;
                          Snake_got_stuck := true;
                          End;
                     End
                Else If (Len_Snake < (lgth_snake_when_stuck  - 10 )) And (Len_snake > 10 )

                     Then Begin
                          Swap_Snake_Head_And_Tail;
                          Moves_since_stuck := 0;
                          Snake_Got_stuck := False;
                          End;
                End
          Else Snake_got_stuck := False;
          Moves_Since_stuck := Moves_since_stuck + 1;
          If  (Screen[snake_x_head+snake_x_move,snake_y_head+snake_y_move].Wall = Created )
             or
       ((snake_x_head+snake_x_move = You_X ) And (snake_y_head+snake_y_move = You_Y ) )
          Then Begin
               Died := True;
               End;

          End;

       Procedure Remove_tail;
       Var I : Integer;

          Begin
          If ((Len_Snake >= Max_Len_Snake) Or Snake_got_stuck) And (Len_Snake > 0)
          Then Begin
               Put_Sym (snake_x_tail,snake_y_tail,Blank);
               Screen[snake_x_tail,snake_y_tail].Sym  := Blank;
               Screen[snake_x_tail,snake_y_tail].Wall := Other;
               For I := 1 To Len_Snake Do Begin
                 Body_X [I-1] := Body_X [I];
                 Body_Y [I-1] := Body_Y [I];
               End;
               Len_Snake    := Len_Snake - 1;
               snake_x_tail := Body_X [0];
               snake_y_tail := Body_Y [0];
               End;
          End { Remove_Tail};

       Begin
       Swaped_head := False;
       Get_Move_For_Snake;
       If Snake_Got_Stuck
       Then Begin
            Remove_tail;
            Get_Move_For_Snake;
            If Snake_Got_Stuck
            Then Begin
                 Remove_tail;
                 Get_Move_For_Snake;
                 End;
            End;
       If (Not Snake_Got_Stuck ) And (Not Swaped_head )
       Then Begin
            Arms := Arm (snake_x_move, snake_y_move);
            If Len_Snake > 0 Then
              Arms := Arms + Arm (Body_X [Len_Snake-1] - snake_x_head,
                                  Body_Y [Len_Snake-1] - snake_y_head);
            Screen[snake_x_head,snake_y_head].Wall := Snake;
            Screen[snake_x_head,snake_y_head].Sym  := Sym_For (Arms);
            Put_Sym (snake_x_head,snake_y_head,Screen[snake_x_head,snake_y_head].Sym);
            snake_x_head := snake_x_head + snake_x_move;
            snake_y_head := snake_y_head + snake_y_move;
            Len_snake := Len_Snake + 1;
            Body_X [Len_Snake] := snake_x_head;
            Body_Y [Len_Snake] := snake_y_head;
            Put_Bold (snake_x_head, snake_y_head, Qix_Head);
            Remove_tail;
            End;
       End; (* of move_snake *)

{--- You --------------------------------------------------------------}

Procedure Move_You;

    Var
      X,Y : Integer;

    Procedure Cal_Inside;
      Var
        X,Sudo_X,Sudo_Y,Lsudo_X,LSudo_Y,
          Max_X,Min_X,Max_Y,Min_Y: Integer;
        Inside_Box,Written_something : Boolean;

      Procedure Max_Or_Min (X,Y:Integer);

        Begin
          If X > Max_X Then
              Max_X := X
          Else
              If X < Min_X Then
                  Min_X := X;
          If Y > Max_Y Then
              Max_Y := Y
          Else
              If Y < Min_Y Then
                  Min_Y := Y;
        End;

     Procedure minix_maxix;
     Var
       Y : integer;

    Begin
    Inside_box := False;
    Written_Something := False;      { was not initialised }
    For Y := Min_Y To Max_Y Do Begin
        If Not (Screen[X,Y].Wall In [Inside,Outside,Snake,Other]) Then Begin
            If Screen [X,Y].Sym In [gr_vert,gr_ltee] Then
                If Inside_Box Then Begin
                    Written_something := False;
                    Inside_box := False
                    End
                Else Inside_Box := True
                Else If Screen[X,y].Sym in [gr_urc,gr_lrc,gr_rtee] Then Begin
                    If Not ( Screen[X,Y].Wall In [TmpN,TmpN2] ) Then Begin
                        Written_Something := False;
                        Inside_Box := False
                        End
                    Else Inside_Box := True;
                End
                Else Begin
                If Written_Something Then Begin
                    Written_Something := False;
                    Inside_Box := False
                    End
                Else Inside_box := True;
                End;
            End
            Else Begin
                If Inside_Box and ( Screen[X,y].Wall = Other ) Then Begin
                    Amt_Filled_In := Amt_Filled_In + 1;
                    If Not Written_Something Then Begin
                        Put_Sym (X, Y, Gr_Fill);
                        Written_Something := True;
                    End
                    Else Put_Sym (X, Y, Gr_Fill);
                    Screen[X,Y].Wall := Outside;
                End
                Else Begin
                    Inside_Box := False;
                    Written_something := False
                End;
            End;
        End;
    End;  (* of minix_maxix *)

     Procedure Teil1;

       Begin
         Sudo_X := snake_x_head;
         Sudo_Y := snake_y_head;
         While Not ( Screen[Sudo_X,Sudo_Y].Wall In [Created,Inside]) Do
           Sudo_X := Sudo_X - 1;
         If Screen[Sudo_X,Sudo_Y].Wall =  Created Then
           Begin
             LSudo_X := Sudo_X;
             LSudo_Y := Sudo_Y;
             Case Screen[Sudo_X,Sudo_Y].Sym Of
               gr_llc, gr_btee, gr_horz : Sudo_Y := Sudo_Y + 1;
               gr_lrc : Sudo_X := Sudo_X - 1;
             End;  (* case *)
             While Screen[Sudo_X,Sudo_Y].Wall = Created Do
               Begin
                 Move_Clockwise(Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
               End;
           End
         Else
           Begin
             LSudo_X := Sudo_X;
             LSudo_Y := Sudo_Y;
             Case Screen[Sudo_X,Sudo_Y].Sym Of
               gr_llc, gr_btee, gr_horz : Sudo_Y := Sudo_Y + 1;
               gr_lrc : Sudo_X := Sudo_X - 1;
             End; (* case *)
           End;
         While Screen[Sudo_X,Sudo_Y].Wall <> Created Do
           Begin
             Move_Clockwise(Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
           End;
         If ( Sudo_X = start_x_creat ) And ( Sudo_Y = start_y_creat )
           Then Dir_You := Clockwise
         Else Dir_You := AntiClockwise;
         Mov_Opp_Clockwise (Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
         Min_X :=  9999;
         Min_Y :=  9999;
         Max_X := -9999;
         Max_Y := -9999;
         While Screen[Sudo_X,Sudo_Y].Wall <> Created Do Begin
             Screen[Sudo_X,Sudo_Y].Wall := Tmp;
             If Screen[Sudo_X,Sudo_Y].Sym = gr_urc Then
               If ( LSudo_X = Sudo_X + 1) Then
                 Screen[Sudo_X,Sudo_Y].Wall := TmpN
               Else
             Else If Screen[Sudo_X,Sudo_Y].Sym = gr_lrc Then
               If (LSudo_Y = Sudo_Y - 1) Then
                 Screen[Sudo_X,Sudo_Y].Wall := TmpN
               Else
             Else If Screen[Sudo_X,Sudo_Y].Sym = gr_rtee Then
               If (Lsudo_X = Sudo_X + 1 ) Then
                 Screen[Sudo_X,Sudo_Y].Wall := TmpN;
             Move_Clockwise(Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
             Max_Or_Min(Sudo_X,Sudo_Y);
           End;
         While ( Screen[Sudo_X,Sudo_Y].Wall = Created ) Do
           Begin
             Screen[Sudo_X,Sudo_Y].Wall := TmpCreat;
             If Screen[Sudo_X,Sudo_Y].Sym = gr_urc Then
               IF ( LSudo_X= Sudo_X + 1) Then
                 Screen[Sudo_X,Sudo_Y].Wall := TmpN2
               Else
             Else If Screen[Sudo_X,Sudo_Y].Sym = gr_lrc Then
               If (LSudo_Y = Sudo_Y - 1) Then
                 Screen[Sudo_X,Sudo_Y].Wall := TmpN2
               Else
             Else If Screen[Sudo_X,Sudo_Y].Sym = gr_rtee Then
               If (Lsudo_X = Sudo_X + 1 ) Then
                 Screen[Sudo_X,Sudo_Y].Wall := TmpN2;
             Max_Or_Min(Sudo_X,Sudo_Y);
          move_clockwise(Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
        End;
      End; (*of Teil1 *)

    Begin
      Teil1;
      For X := Min_X To Max_X Do Minix_Maxix;
      While Screen[Sudo_X,Sudo_Y].Wall in [Tmp,TmpN] Do
        Begin
          Screen[Sudo_X,Sudo_Y].Wall := Outside;
          Max_Or_Min(Sudo_X,Sudo_Y);
          Move_Clockwise(Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
        End;
       Amt_Filled_In := Amt_Filled_In - 2;
       While Screen[Sudo_X,Sudo_Y].Wall in [TmpCreat,Created,TmpN2] Do
         Begin
           Amt_Filled_In := Amt_Filled_In + 1;
           Screen[Sudo_X,Sudo_Y].Wall := INside;
           Max_Or_Min(Sudo_X,Sudo_Y);
           Move_Clockwise(Sudo_X,Sudo_Y,LSudo_X,LSudo_Y);
         End;
       If ( Not Marked_Clock_Greeb ) or ( num_mar_clock_greeb > 0 ) Then
         Begin   { > 0 If Marked When Inside }
           Marked_Clock_Greeb := True;
           mark_x_clock_greeb := last_x_clock_greeb;
           mark_y_clock_greeb := last_y_clock_greeb;
           num_mar_clock_greeb := 0;
         End;
       If ( Not Marked_Anti_Greeb ) or ( Num_mar_anti_greeb > 0 ) Then
         Begin
           Marked_Anti_Greeb := True;
           mark_x_anti_greeb := last_x_anti_greeb;
           mark_y_anti_greeb := last_y_anti_greeb;
           Num_mar_anti_greeb := 0;
         End;
       End;

     Function Val_Mo:Boolean;

       Function Val_Mo_Clockwise(X,Y,LX,LY,NX,NY:Integer):Boolean;
         Begin
           Move_Clockwise(X,Y,LX,LY);
           If ( X = NX ) And ( Y = NY ) Then
             Val_Mo_Clockwise := True
           Else Val_Mo_Clockwise := False;
         End; (* Val_Mo_Clockwise *)

       Function VAl_MO_Anti_Clockwise(X,Y,LX,LY,NX,NY:Integer):Boolean;
         Begin
           Move_Anti_Clockwise(X,Y,LX,LY);
           If ( X = NX ) And ( Y = NY ) Then
             Val_MO_Anti_Clockwise := True
           Else Val_Mo_Anti_Clockwise := False;
         End; {Val_MO_Anti_Clockwise}

      Begin
        If ( You_X = Lst_You_X ) And ( You_Y = Lst_You_Y ) Then Begin
            Val_Mo := True;
            If Dir_You = Clockwise Then
              Dir_You := AntiClockwise
            Else Dir_You := Clockwise;
          End
        Else
          Begin
            If Dir_You = Clockwise Then
              Begin
                If Val_Mo_Clockwise (X,Y,Lst_You_X,Lst_You_Y,You_X,You_Y) Then
                  Val_Mo := True
                Else Val_Mo := False;
              End
            Else
              Begin
                If Val_Mo_Anti_Clockwise(X,Y,Lst_You_X,Lst_You_Y,You_X,You_Y)
                  Then
                    Val_Mo := True
                Else Val_Mo := False;
              End;
          End;
      End; (* Val_MO *)

    Procedure Esac;

      Begin
        Case Screen [You_X ,You_Y].Wall Of Other:
            Begin
              If Can_Create_Wall Then Begin
                If Not Creating_Wall Then Begin
                  Moves_since_stuck :=  999;
                  snake_x_after     := 9999;
                  snake_y_after     := 9999;
                  start_x_creat     := X;
                  start_y_creat     := Y;
                  l_start_x_creat   := Lst_You_X;
                  l_start_y_creat   := Lst_You_Y;
                  Dir_When_Start_Creat := Dir_You;
                End;
                Screen[X,y].Sym  := Correct_Sym(X,Y,You_X,You_Y);
                Screen[X,Y].Wall := Created;
                Creating_Wall    := True;
                Lst_You_X := X;
                Lst_You_Y := Y;
              End
              Else
                Begin
                  You_X := X;
                  You_Y := Y;
                End;
            End;

          Snake:
            Begin
              If ( Can_Create_Wall ) Then Begin
                Died := True;
                If Not Creating_Wall Then Begin
                  snake_x_after := 9999;
                  snake_y_after := 9999;
                  start_x_creat := X;
                  start_y_creat := Y;
                  l_start_x_creat := Lst_You_X;
                  l_start_y_creat := Lst_You_Y;
                  Dir_When_Start_Creat := Dir_You;
                End;
                Screen[X,y].Sym  := Correct_Sym(X,Y,You_X,You_Y);
                Screen[X,Y].Wall := Created;
                Creating_Wall := True;
                Lst_You_X := X;
                Lst_You_Y := Y;
              End
              Else
                Begin
                  You_X := X;
                  You_Y := Y;
                End;
            End;
          Inside  : Begin
            If Creating_Wall Then Begin  { Have Created A Box }
              Creating_Wall    := False;
              Can_Create_Wall  := False;
              Screen[X,Y].Sym  := Correct_Sym(X,Y,You_X,You_Y);
              Screen[X,Y].Wall := Created;
              Put_Sym (X,Y,Screen[X,Y].Sym);
              Put_Bold (You_X, You_Y, You);
              Screen[You_X,You_Y].Sym  := Correct_Sym(You_X,You_Y,You_X,You_Y);
              Screen[You_X,You_Y].Wall := Created;
              Cal_Inside;
              If Moving_Extra_Greebly Then     { it disappears }
                Put_Sym (extra_x_greeb, extra_y_greeb, Screen [extra_x_greeb,extra_y_greeb].Sym);
              Moving_Extra_Greebly := False;
              If Amt_Filled_In > Area_Needed Then Begin
                Show_Score;
                Score       := Score + Amt_Filled_In + (Amt_Filled_In - Area_Needed);
                Old_Percent := Percent;
                If (Percent > 80) And New_Life Then Begin
                  New_Life := False;
                  Lives    := Lives + 1;
                  Show_Lives;
                End;
                Beep;
                Delay (1000);
                Ini_Screen;
              End
              Else Begin
                Show_Score;
                Lst_You_X := X;
                Lst_You_Y := Y;
              End;
            End
          Else If Not Val_Mo Then Begin
               You_X := X;
               You_Y := Y;
            End
          Else Begin
            Lst_You_X := X;
            Lst_You_Y := Y;
          End;
        End;

          Created :
            Begin
              If Not Moving_Extra_Greebly Then Begin
                Moving_Extra_Greebly := True;
                Extra_X_Greeb        := Start_X_Creat;
                Extra_Y_Greeb        := Start_Y_Creat;
                L_Extra_X_Greeb      := L_Start_X_Creat;
                L_Extra_Y_Greeb      := L_Start_Y_Creat;
                Put_Bold (extra_x_greeb, extra_y_greeb, Greebly);
              End;
              you_X := X;
              You_Y := Y;
            End;

          OutSide :
            Begin
              You_X := X;
              You_Y := Y;
            End;
         End { Case };
       End;         (* Esac *)

    Begin
      X := You_X;
      Y := You_Y;
      You_X := You_X + Move_X;
      You_Y := You_Y + Move_Y;
      Esac;
      If ((You_X=snake_x_head)  And (You_Y=snake_y_head))  Or
         ((You_X=clock_x_greeb) And (You_Y=clock_y_greeb)) Or
         ((You_X=anti_x_greeb)  And (You_Y=anti_y_greeb))  Then Died := True;
      If Not (X = You_X) Or Not (Y = You_Y) Then Put_Sym (X,Y,Screen [X,Y].Sym);
      Put_Bold (You_X, You_Y, You);
      Delay (Delay_Time);
    End;  (* move_you *)

{--- Help screen and keys ---------------------------------------------}

  Procedure Hlp_Scr;   (* help screen for QIX *)
  Const
    Grade : Array [1..3] Of String [8] = (' Easy ', ' Medium ', ' Hard ');
    Gr_Col: Array [1..3] Of Integer    = (55, 62, 71);
  Var
    Count, Key : Integer;

    Begin
      ClrScr;
      Write (Graphics, Gr_Ulc);
      For Count := 2 To 79 Do Write (Gr_Horz);
      Write (Gr_Urc);
      For Count := 2 To 22 Do Begin
        GotoXY ( 1, Count);  Write (Gr_Vert);
        GotoXY (80, Count);  Write (Gr_Vert);
      End;
      GotoXY (1, 23);
      Write (Gr_Llc);
      For Count := 2 To 79 Do Write (Gr_Horz);
      Write (Gr_Lrc);

      GotoXY (32,3);
      Write (' ',Gr_Horz,Gr_Horz,Gr_Urc,'  ',Gr_Horz,Gr_Ttee,Gr_Horz);
      Write ('  ',Gr_Horz,Gr_Urc,' ',Gr_Ulc,Alphas,'-      Qix   ');
      Write (Graphics,' ',Qix_Head,Gr_Horz,Gr_Horz,Gr_Horz,Gr_Horz,Gr_Horz);
      GotoXY (67,3);
      Write (Gr_Urc,' ',Gr_Ulc,Gr_Horz,Gr_Horz,Gr_Horz,Gr_Horz,Gr_Horz);
      GotoXY (31,4);
      Write (Gr_Ulc,Gr_Lrc,'  ',Gr_Vert,'   ',Gr_Vert,'    ',Gr_Llc,Gr_Ttee,Gr_Lrc);
      GotoXY (64,4);
      Write (Gr_Ulc,Gr_Horz,Gr_Horz,Gr_Lrc,' ',Gr_Vert);
      GotoXY (31,5);
      Write (Gr_Vert,'  ',Gr_Urc,Gr_Vert,'   ',Gr_Vert);
      Write ('    ',Gr_Ulc,Gr_Btee,Gr_Urc);
      GotoXY (64,5);
      Write (Gr_Llc,Gr_Horz,Gr_Horz,Gr_Horz,Gr_Horz,Gr_Lrc);
      GotoXY (31,6);
      Write (Gr_Llc,Gr_Horz,Gr_Horz,Gr_Btee,Gr_Btee,Gr_Urc,' ',Gr_Horz,Gr_Btee);
      Write (Gr_Horz,'  ',Gr_Horz,Gr_Lrc,' ',Gr_Llc,Gr_Horz);
      GotoXY (36,7);
      Write (Gr_Llc, Alphas);

      Put_Text ( 7, 39, '', '7/12/84 updates by R.Bartlein');
      Put_Text ( 8, 39, '', '29/08/87 updates by H.Zangger');
      Put_Text ( 2,  3, '', 'Divvy up the area and avoid obstacles!');
      Put_Text ( 5,  8, '', 'You      - ');   Write (Bold, You, Norm_Vid);
      Put_Text ( 6,  8, '', 'Hornet   - ');   Write (Bold, Greebly, Norm_Vid);
      Put_Text (10,  5, '', 'Obstacles: Qix    - Kills, finding You on a non-closed fence;');
      Put_Text (11, 16, '', 'Hornet - Flies on the outside border and kills on contact');
      Put_Text (13,  5, '', 'Directions   : 5 - Up');
      Put_Text (15, 13, '', '1 - Left   3 - Right');
      Put_Text (17, 20, '', '2 - Down');
      Put_Text (18, 13, '', 'or use the arrow keys');
      Put_Text (13, 43, '', 'New screen once 75% fenced in');
      Put_Text (15, 43, '', 'More points for areas above 75%.');
      Put_Text (17, 43, '', 'Extra life for more than 80%.');
      Put_Text (20,  4, '', 'Start a fence:   <Space-bar> or 0');
      Put_Text (21,  4, '', 'P: Pause   S: Sound on/off');
      Put_Text (19, 43, '', 'Difficulty:');
      Put_Text (21, 43, Rev_Vid, 'Start <Space or Return>');
      Put_Text (21, 68, '', 'Q: Stop');
      GotoXY (14, 24);
      Write (D_Wide, Blink, Bold, '** QIX **', Norm_Vid);

      Difficulty := 1;
      Repeat
        For Count := 1 To 3 Do
          If Count = Difficulty
            Then Put_Text (19, Gr_Col [Count], Rev_Vid, Grade [Count])
            Else Put_Text (19, Gr_Col [Count], '',      Grade [Count]);
        Flush (Output);
        Key := Next_Key (1000);
        Case Key Of
          K_Up,   K_Left  : If Difficulty > 1 Then Difficulty := Difficulty - 1
                                              Else Difficulty := 3;
          K_Down, K_Right : If Difficulty < 3 Then Difficulty := Difficulty + 1
                                              Else Difficulty := 1;
          K_Sound         : Begin
                              Sound_Ok := Not Sound_Ok;
                              Beep;
                            End;
          K_Quit          : Begin
                              GotoXY (1, 24);
                              Write (S_Wide);
                              Halt;
                            End;
        End;
      Until Key = K_Fence;
      GotoXY (1, 24);
      Write (S_Wide);                    { status line is normal width }
    End;

  Procedure End_Of_Game (Aborted: Boolean);     { was Abort }
    Begin
      Score := Score + Amt_Filled_In;
      Amt_Filled_In := 0;
      Top_Proc (Aborted);
    End;

  Procedure Get_Move;
    Begin
      Case GetKey Of
        K_Fence : Can_Create_Wall := True;
        K_Left  : Begin
                    Move_X :=  0;
                    Move_Y := -1;
                  End;
        K_Right : Begin
                    Move_X :=  0;
                    Move_Y :=  1;
                  End;
        K_Up    : Begin
                    Move_X := -1;
                    Move_Y :=  0;
                  End;
        K_Down  : Begin
                    Move_X :=  1;
                    Move_Y :=  0;
                  End;
        K_Pause : Begin
                    Put_Text (24, 71, Rev_Vid, ' PAUSED  ');
                    Flush (Output);
                    Flush_Keys;
                    While Raw_Key (1000) = R_None Do;
                    Show_Sound;
                  End;
        K_Sound : Begin
                    Sound_Ok := Not Sound_Ok;
                    Show_Sound;
                  End;
        K_Quit  : Begin
                    End_Of_Game (True);
                    Halt;
                  End;
      End;
    End; (* Get_Move *)


{--- Lost a life ------------------------------------------------------}

Procedure Have_Died;
Var
  Dummy,
  Sudo_X,
  Sudo_Y   : Integer;

  Begin
    Died  := False;
    Lives := Lives - 1;
    Show_Lives;
    If Lives > 0 Then Begin
      If Creating_wall Then Begin
        If Moving_Extra_Greebly Then
          Put_Sym (extra_x_greeb, extra_y_greeb, Screen [extra_x_greeb, extra_y_greeb].Sym);
        Moving_Extra_Greebly := False;
        { Erase the fence. The original walked back along it, and could erase
          a part of the Qix or the outside wall as well. }
        For Sudo_X := 1 To 23 Do
          For Sudo_Y := 1 To 80 Do
            If (Screen [Sudo_X,Sudo_Y].Wall = Created) And
               Not ((Sudo_X = start_x_creat) And (Sudo_Y = start_y_creat)) Then Begin
              Screen [Sudo_X,Sudo_Y].Sym  := Blank;
              Screen [Sudo_X,Sudo_Y].Wall := Other;
              Put_Sym (Sudo_X, Sudo_Y, Blank);
            End;
        Creating_wall := False;
        Screen [start_x_creat,start_y_creat].Wall := Inside;
        Screen [start_x_creat,start_y_creat].Sym  :=
          Correct_Sym (start_x_creat,start_y_creat,start_x_creat,start_y_creat);
        Put_Sym (start_x_creat, start_y_creat, Screen [start_x_creat,start_y_creat].Sym);
        Put_Sym (You_X, You_Y, Screen [You_X,You_Y].Sym);
        You_X     := start_x_creat;
        You_Y     := start_y_creat;
        lst_you_X := l_start_x_creat;
        lst_you_Y := l_start_y_creat;
        Dir_You   := Dir_When_Start_Creat;
      End;
      Beep;
      Delay (1000);
      Put_Bold (snake_x_head, snake_y_head, Qix_Head);
      Put_Bold (You_x, You_y, You);
      Put_Sym (clock_x_greeb, clock_y_greeb, Screen [clock_x_greeb, clock_y_greeb].Sym);
      Put_Sym (anti_x_greeb,   anti_y_greeb, Screen [anti_x_greeb,  anti_y_greeb ].Sym);
      Can_Create_wall := False;
      For Dummy := 1 to 4 Do Move_Greeblys;
    End;
  End  {Have_Died};

{--- Main Program ------------------------------------------------------}
Begin
  Sound_Ok := True;
  Crt_Init;
  Hlp_Scr;
  Delay_Time := (4 - Difficulty) * Delay_Const;
  Initialise;

  Repeat
    If Lives < 1 Then Begin
      Put_Text (24, 71, Rev_Vid, 'GAME OVER');
      Delay (2500);
      End_Of_Game (False);
      Ini_Game;
    End;
    Get_Move;
    Move_You;
    If Not Died Then Begin
      Move_Snake;
      Move_Greeblys;
      { the higher the level, the more extra moves they get }
      If (Rand (Level) >= 4) And (Not Died) Then Begin
        Move_Greeblys;
        If (Rand (Level) >= 5) And (Not Died) Then Begin
          Move_Snake;
          If (Rand (Level) >= 6) And (Not Died) Then Begin
            Move_Greeblys;
            If (Rand (Level) >= 7) And (Not Died) Then Begin
              Move_Snake;
              If (Rand (Level) >= 8) And (Not Died) Then Begin
                Move_Greeblys;
                If (Rand (Level) >= 9) And (Not Died) Then Move_Snake;
              End;
            End;
          End;
        End;
      End;
    End;
    If Died Then Have_Died;
  Until False;       { Q leaves the game, see Get_Move }
End.
