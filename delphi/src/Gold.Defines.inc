{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Shared compiler switches. Include right after the unit/program line. }
{$IFDEF FPC}
  {$MODE DELPHIUNICODE}
  {$POINTERMATH ON}
{$ENDIF}
{$IFNDEF FPC}
  {$POINTERMATH ON}
{$ENDIF}
{$R-}{$Q-}
