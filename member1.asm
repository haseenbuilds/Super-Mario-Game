; =====================================================================
;  MARIO.ASM  -  Super Mario Engine  (EL2003 COAL Semester Project)
;  NASM, 16-bit real mode, .COM file, run in DOSBox
;  Build : nasm mario.asm -f bin -o mario.com
;  Only db / dw / dd data directives, no local (dot) labels, no EQU,
;  no instructions beyond the course book (chapters 1 to 10).
; =====================================================================
[org 0x0100]
        jmp  start

; =====================================================================
; MODULE 1 : DATA  (named constants kept as words, grouped by purpose)
; =====================================================================
; ---- physics constants, 8.8 fixed point (value / 256 = pixels per frame) ----
c_accel:    dw 0x0020          ; walk acceleration  0.125
c_brake:    dw 0x0040          ; braking (opposite key) 0.25
c_fric:     dw 0x0010          ; friction 0.0625
c_walk:     dw 0x0180          ; max walk speed  1.5
c_walk_n:   dw 0xFE80          ; -1.5
c_run:      dw 0x0280          ; max run speed   2.5
c_run_n:    dw 0xFD80          ; -2.5
c_grav:     dw 0x0040          ; gravity 0.25
c_jump:     dw 0xFA00          ; jump start speed -6.0 (about 4.3 tiles, can stand on blocks)
c_cut:      dw 0xFE00          ; jump cut-off speed -2.0
c_fall:     dw 0x0400          ; maximum fall speed 4.0
c_bounce:   dw 0xFD00          ; stomp bounce -3.0
c_bounce2:  dw 0xFB00          ; stomp bounce with Space held -5.0
c_dhop:     dw 0xF900          ; death hop -7.0
c_shell:    dw 0x0300          ; sliding shell speed 3.0
c_shell_n:  dw 0xFD00          ; -3.0
c_mush:     dw 0x0100          ; mushroom speed 1.0

; ---- game state numbers (index into state_table) ----
; 0 TITLE  1 PLAYING  2 PAUSED  3 DYING  4 LIFE LOST  5 WIN  6 LEVEL COMPLETE  7 GAME OVER  8 EXIT
state_table: dw st_title, st_playing, st_paused, st_dying, st_lifelost, st_win, st_complete, st_gameover, st_exit
state:      dw 0
menu_sel:   dw 0               ; 0 = START GAME, 1 = EXIT
phase_timer: dw 0              ; frame counter for dying / life lost / win screens
win_phase:  dw 0
bonus_done: dw 0

; ---- system ----
ticks:      dw 0               ; timer ticks (written by timer ISR)
subsec:     dw 0               ; ticks inside the current second
secs:       dw 0               ; whole seconds not yet consumed by the game clock
oldkb:      dd 0               ; saved INT 09h vector
oldtimer:   dd 0               ; saved INT 08h vector
bufseg:     dw 0               ; segment of the off-screen frame buffer
font_seg:   dw 0               ; ROM 8x8 font location
font_off:   dw 0

; ---- hero (positions are 16.8 fixed point: lo word = fraction + low pixel byte, hi word = rest) ----
hx_lo:      dw 0x2000          ; world x of sprite left edge (start x = 32)
hx_hi:      dw 0
hy_lo:      dw 0xA000          ; y of the FEET line (start 160)
hy_hi:      dw 0
hvx:        dw 0               ; horizontal speed 8.8 signed
hvy:        dw 0               ; vertical speed 8.8 signed
h_ground:   dw 0               ; on_ground
h_hp:       dw 1               ; health 1 = Small, 2 = Super
h_inv:      dw 0               ; invulnerability frames
h_chain:    dw 0               ; stomp chain counter
h_face:     dw 0               ; 0 right, 1 left
h_prevfeet: dw 160             ; feet y of the previous frame
h_hidden:   dw 0
anim:       dw 0               ; animation frame counter
die_flag:   dw 0
die_pit:    dw 0
flag_hit:   dw 0
stomped:    dw 0               ; set when Mario stomped something this frame
pop_timer:  dw 0               ; coin popping out of a block
pop_x:      dw 0
pop_y:      dw 0
cam:        dw 0               ; camera_x

; ---- score / coins / lives / clock ----
score_lo:   dw 0
score_hi:   dw 0
coins:      dw 0
lives:      dw 3
timeleft:   dw 300

; ---- temporaries ----
box_l:      dw 0
box_t:      dw 0
box_r:      dw 0
box_b:      dw 0
lim_p:      dw 0
lim_n:      dw 0
t_col:      dw 0
t_row:      dw 0
t_x:        dw 0
ent_x:      dw 0
ent_y:      dw 0

; ---- keyboard tables (128 scan codes) ----
keys:                           ; 1 = key currently held
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
hit:                            ; 1 = key newly pressed (cleared when read)
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

; ---- tables ----
tile_solid: db 0,1,1,1,1,1,1,1,1,1,1,0,0,1,0       ; 1 = solid, index = tile code
tile_art:   dw 0, art_ground, art_brick, art_qblock, art_qblock, art_empty
            dw art_pipe_tl, art_pipe_tr, art_pipe_bl, art_pipe_br, art_stair
            dw 0, art_pole, 0, art_pole_top
hero_sprites: dw spr_small_stand, spr_small_run, spr_small_jump
              dw spr_super_stand, spr_super_run, spr_super_jump
ent_sprite: dw 0, spr_goomba, spr_goomba_flat, spr_koopa, spr_shell, spr_shell, spr_mush
chain_pts:  dw 100,200,400,500,800,1000,2000,4000,5000,8000
flag_pts:   dw 5000,5000,5000,5000,2000,800,400,400,100,100,100,100   ; by map row of Mario's feet

; ---- palette: index, red, green, blue (6-bit values) ----
pal_table:  db 16,23,37,63      ; sky
            db 17,62,45,30      ; skin
            db 18,52,24,4       ; brick orange
            db 19,24,10,2       ; dark brown
            db 20,58,6,6        ; red
            db 21,6,10,52       ; blue
            db 22,63,52,8       ; gold
            db 23,6,50,10       ; pipe green
            db 24,0,24,2        ; dark green
            db 25,40,22,8       ; goomba brown
            db 26,12,52,14      ; koopa green
            db 27,63,63,40      ; cream
            db 28,58,44,26      ; tan
            db 29,36,34,34      ; grey
            db 30,34,63,34      ; light green
            db 31,2,2,3         ; near black
; letters used in the art -> palette numbers
char_map:   db ".KWRBSNYGDPOLTUEH"
color_map:  db 0,31,15,20,21,17,25,22,26,24,23,18,19,28,16,29,30

; ---- strings (0 terminated) ----
s_score:    db "SCORE",0
s_coins:    db "COINS",0
s_world:    db "WORLD",0
s_time:     db "TIME",0
s_lives:    db "LIVES",0
s_w11:      db "1-1",0
s_x:        db "x",0
s_title1:   db "SUPER MARIO",0
s_title2:   db "ENGINE",0
s_start:    db "START GAME",0
s_exit:     db "EXIT",0
s_arrow:    db ">",0
s_hint1:    db "ARROWS MOVE  SHIFT RUN",0
s_hint2:    db "SPACE JUMP  P PAUSE",0
s_team:     db "BY: HaseenUllah,Samreen Aliha",0
s_paused:   db "PAUSED",0
s_world2:   db "WORLD 1-1",0
s_gameover: db "GAME OVER",0
s_final:    db "FINAL SCORE",0
s_enter:    db "PRESS ENTER",0
s_complete: db "LEVEL COMPLETE",0
s_timeleft: db "TIME LEFT",0
s_x50:      db "X 50",0

; ---- data-driven screens: rectangles x,y,w,h,colour (w = 0 ends) ----
title_rects: dw 24,24,272,152,0
             dw 28,28,264,144,14
             dw 31,31,258,138,21
             dw 0,0,0,0,0
; text records x,y,string,colour,scale (x = 0 ends)
title_texts: dw 72,44,s_title1,14,2
             dw 112,66,s_title2,14,2
             dw 76,92,s_hint1,15,1
             dw 88,104,s_hint2,15,1
             dw 88,118,s_start,15,2
             dw 88,142,s_exit,15,2
             dw 84,162,s_team,28,1
             dw 0,0,0,0,0
hud_labels:  dw 4,0,s_score,15,1
             dw 64,0,s_coins,15,1
             dw 112,0,s_world,15,1
             dw 160,0,s_time,15,1
             dw 204,0,s_lives,15,1
             dw 112,8,s_w11,14,1
             dw 64,8,s_x,14,1
             dw 204,8,s_x,14,1
             dw 0,0,0,0,0
lost_texts:  dw 88,50,s_world2,15,2
             dw 156,100,s_x,15,2
             dw 0,0,0,0,0
over_texts:  dw 52,50,s_gameover,12,3
             dw 116,100,s_final,15,1
             dw 116,150,s_enter,14,1
             dw 0,0,0,0,0
done_texts:  dw 48,30,s_complete,14,2
             dw 96,90,s_score,15,1
             dw 96,106,s_coins,15,1
             dw 96,122,s_timeleft,15,1
             dw 208,122,s_x50,15,1
             dw 116,160,s_enter,14,1
             dw 0,0,0,0,0

; ===== GENERATED BY gen_art.py : character-art sprites and tiles =====
; Each sprite is 16 characters per row. InitGraphicsData converts the letters
; to palette numbers once at start-up ('.' = transparent colour 0).
gfx_start:
spr_small_stand:
        db "................"
        db "....RRRRRR......"
        db "...RRRRRRRRRR..."
        db "...NNNSSNS......"
        db "..NSNSSSNSSS...."
        db "..NSNNSSSNSSS..."
        db "..NNSSSSNNNN...."
        db "....SSSSSSS....."
        db "...RRBRRRR......"
        db "..RRRBRRBRRR...."
        db ".RRRRBBBBRRRR..."
        db ".SSRBYBBYBRSS..."
        db ".SSSBBBBBBSSS..."
        db ".SSBBBBBBBBSS..."
        db "...BBB..BBB....."
        db "..NNNN..NNNN...."
spr_small_run:
        db "................"
        db "....RRRRRR......"
        db "...RRRRRRRRRR..."
        db "...NNNSSNS......"
        db "..NSNSSSNSSS...."
        db "..NSNNSSSNSSS..."
        db "..NNSSSSNNNN...."
        db "....SSSSSSS....."
        db "...RRBRRRR......"
        db "..RRRBRRBRRR...."
        db ".RRRRBBBBRRRR..."
        db ".SSRBYBBYBRSS..."
        db ".SSBBBBBBBBSS..."
        db "..BBBBBBBBBB...."
        db ".NNNBBB..BBN...."
        db ".NNN.....NNN...."
spr_small_jump:
        db "................"
        db "....RRRRRR......"
        db "...RRRRRRRRRR..."
        db "...NNNSSNS...SS."
        db "..NSNSSSNSSS.SS."
        db "..NSNNSSSNSSS.S."
        db "..NNSSSSNNNN..S."
        db "....SSSSSSS.RR.."
        db "...RRBRRRRRRRR.."
        db "..RRRBRRBRRRRR.."
        db ".RRRRBBBBBRRRR.."
        db ".SSRBYBBYBBBSS.."
        db ".SS.BBBBBBBB.SS."
        db "...BBBBBBBBBB..."
        db "..NNBBB..BBBNN.."
        db ".NNNN......NNNN."
spr_super_stand:
        db "................"
        db "................"
        db "....RRRRRR......"
        db "....RRRRRR......"
        db "...RRRRRRRRRR..."
        db "...RRRRRRRRRR..."
        db "...NNNSSNS......"
        db "...NNNSSNS......"
        db "..NSNSSSNSSS...."
        db "..NSNSSSNSSS...."
        db "..NSNNSSSNSSS..."
        db "..NSNNSSSNSSS..."
        db "..NNSSSSNNNN...."
        db "..NNSSSSNNNN...."
        db "....SSSSSSS....."
        db "....SSSSSSS....."
        db "...RRBRRRR......"
        db "...RRBRRRR......"
        db "..RRRBRRBRRR...."
        db "..RRRBRRBRRR...."
        db ".RRRRBBBBRRRR..."
        db ".RRRRBBBBRRRR..."
        db ".SSRBYBBYBRSS..."
        db ".SSRBYBBYBRSS..."
        db ".SSSBBBBBBSSS..."
        db ".SSSBBBBBBSSS..."
        db ".SSBBBBBBBBSS..."
        db ".SSBBBBBBBBSS..."
        db "...BBB..BBB....."
        db "...BBB..BBB....."
        db "..NNNN..NNNN...."
        db "..NNNN..NNNN...."
spr_super_run:
        db "................"
        db "................"
        db "....RRRRRR......"
        db "....RRRRRR......"
        db "...RRRRRRRRRR..."
        db "...RRRRRRRRRR..."
        db "...NNNSSNS......"
        db "...NNNSSNS......"
        db "..NSNSSSNSSS...."
        db "..NSNSSSNSSS...."
        db "..NSNNSSSNSSS..."
        db "..NSNNSSSNSSS..."
        db "..NNSSSSNNNN...."
        db "..NNSSSSNNNN...."
        db "....SSSSSSS....."
        db "....SSSSSSS....."
        db "...RRBRRRR......"
        db "...RRBRRRR......"
        db "..RRRBRRBRRR...."
        db "..RRRBRRBRRR...."
        db ".RRRRBBBBRRRR..."
        db ".RRRRBBBBRRRR..."
        db ".SSRBYBBYBRSS..."
        db ".SSRBYBBYBRSS..."
        db ".SSBBBBBBBBSS..."
        db ".SSBBBBBBBBSS..."
        db "..BBBBBBBBBB...."
        db "..BBBBBBBBBB...."
        db ".NNNBBB..BBN...."
        db ".NNNBBB..BBN...."
        db ".NNN.....NNN...."
        db ".NNN.....NNN...."
spr_super_jump:
        db "................"
        db "................"
        db "....RRRRRR......"
        db "....RRRRRR......"
        db "...RRRRRRRRRR..."
        db "...RRRRRRRRRR..."
        db "...NNNSSNS...SS."
        db "...NNNSSNS...SS."
        db "..NSNSSSNSSS.SS."
        db "..NSNSSSNSSS.SS."
        db "..NSNNSSSNSSS.S."
        db "..NSNNSSSNSSS.S."
        db "..NNSSSSNNNN..S."
        db "..NNSSSSNNNN..S."
        db "....SSSSSSS.RR.."
        db "....SSSSSSS.RR.."
        db "...RRBRRRRRRRR.."
        db "...RRBRRRRRRRR.."
        db "..RRRBRRBRRRRR.."
        db "..RRRBRRBRRRRR.."
        db ".RRRRBBBBBRRRR.."
        db ".RRRRBBBBBRRRR.."
        db ".SSRBYBBYBBBSS.."
        db ".SSRBYBBYBBBSS.."
        db ".SS.BBBBBBBB.SS."
        db ".SS.BBBBBBBB.SS."
        db "...BBBBBBBBBB..."
        db "...BBBBBBBBBB..."
        db "..NNBBB..BBBNN.."
        db "..NNBBB..BBBNN.."
        db ".NNNN......NNNN."
        db ".NNNN......NNNN."
spr_goomba:
        db "................"
        db "......NNNN......"
        db "....NNNNNNNN...."
        db "...NNNNNNNNNN..."
        db "..NNNNNNNNNNNN.."
        db ".NNLLNNNNNNLLNN."
        db ".NWWWNNNNNNWWWN."
        db ".NWKWNNNNNNWKWN."
        db ".NNNNNNNNNNNNNN."
        db "..NNNTTTTTTNNN.."
        db "...NTTTTTTTTN..."
        db "....TTTTTTTT...."
        db "....NTTTTTTN...."
        db "..KKKKK..KKKKK.."
        db ".KKKKKKK.KKKKKK."
        db ".KKKKK....KKKKK."
spr_goomba_flat:
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "....NNNNNNNN...."
        db "..NNNNNNNNNNNN.."
        db ".NNLWWNNNNWWLNN."
        db ".NNNNNNNNNNNNNN."
        db "..NNTTTTTTTTNN.."
        db "..KKKKKKKKKKKK.."
spr_koopa:
        db "................"
        db "....GGGG........"
        db "...GGGGGG......."
        db "..YGWKGGG......."
        db "..YGGGGG........"
        db "...GGGGG.DDDD..."
        db "....GGG.DHHHHD.."
        db "....GGGDDHHHHDD."
        db "...GGGGDDHHHHDD."
        db "...GGGGDDHHHHDD."
        db "...GGGGDDDDDDDD."
        db "....GGG.DDDDDD.."
        db "....GGGGGGGGGG.."
        db "....YYY..YYY...."
        db "...YYYY..YYYY..."
        db "...YYYY..YYYY..."
spr_shell:
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "................"
        db "....DDDDDDDD...."
        db "...DDHHHHHHDD..."
        db "..DDHHDDDDHHDD.."
        db "..DHHDDHHDDHHD.."
        db ".DDHHDDHHDDHHDD."
        db ".DDDDDDDDDDDDDD."
        db ".TTTTTTTTTTTTTT."
        db "..TTTTTTTTTTTT.."
        db "...TTTTTTTTTT..."
        db "....TTTTTTTT...."
spr_mush:
        db "................"
        db "......RRRR......"
        db "....RRWWRRRR...."
        db "...RRWWWWRRRR..."
        db "..RRRWWWWRRRRRR."
        db "..RWWRRRRRRWWRR."
        db ".RRWWRRRRRRWWRRR"
        db ".RRRRRRRRRRRRRRR"
        db ".RRRRRRRRRRRRRR."
        db "....SSSSSSSS...."
        db "...SSKSSSSKSS..."
        db "...SSKSSSSKSS..."
        db "...SSSSSSSSSS..."
        db "....SSSSSSSS...."
        db ".....SSSSSS....."
        db "................"
spr_coin:
        db "................"
        db "................"
        db ".....YYYYYY....."
        db "....YYYYYYYY...."
        db "....YYWWYYYY...."
        db "....YYWWYYYY...."
        db "....YYWYYYYY...."
        db "....YYWYYYYY...."
        db "....YYWYYYYY...."
        db "....YYWYYYYY...."
        db "....YYYYYYYY...."
        db "....YYYYYYYY...."
        db ".....YYYYYY....."
        db "................"
        db "................"
        db "................"
spr_heart_full:
        db "................"
        db "................"
        db "................"
        db "...RRRR..RRRR..."
        db "..RRRRRRRRRRRR.."
        db "..RRWRRRRRRRRR.."
        db "..RRRRRRRRRRRR.."
        db "..RRRRRRRRRRRR.."
        db "...RRRRRRRRRR..."
        db "....RRRRRRRR...."
        db ".....RRRRRR....."
        db "......RRRR......"
        db ".......RR......."
        db "................"
        db "................"
        db "................"
spr_heart_empty:
        db "................"
        db "................"
        db "................"
        db "...EEEE..EEEE..."
        db "..EEEEEEEEEEEE.."
        db "..EEEEEEEEEEEE.."
        db "..EEEEEEEEEEEE.."
        db "..EEEEEEEEEEEE.."
        db "...EEEEEEEEEE..."
        db "....EEEEEEEE...."
        db ".....EEEEEE....."
        db "......EEEE......"
        db ".......EE......."
        db "................"
        db "................"
        db "................"
art_ground:
        db "HHHHHHHHHHHHHHHH"
        db "DDDDDDDDDDDDDDDD"
        db "NNNNNNLNNNNNNNLN"
        db "NLNNNNNNNLNNNNNN"
        db "NNNNLNNNNNNNLNNN"
        db "NNNNNNNLNNNNNNNL"
        db "NNLNNNNNNNLNNNNN"
        db "NNNNNLNNNNNNNLNN"
        db "LNNNNNNNLNNNNNNN"
        db "NNNLNNNNNNNLNNNN"
        db "NNNNNNLNNNNNNNLN"
        db "NLNNNNNNNLNNNNNN"
        db "NNNNLNNNNNNNLNNN"
        db "NNNNNNNLNNNNNNNL"
        db "NNLNNNNNNNLNNNNN"
        db "NNNNNLNNNNNNNLNN"
art_brick:
        db "OOOOOOOLOOOOOOOL"
        db "OOOOOOOLOOOOOOOL"
        db "OOOOOOOLOOOOOOOL"
        db "LLLLLLLLLLLLLLLL"
        db "OOOLOOOOOOOLOOOO"
        db "OOOLOOOOOOOLOOOO"
        db "OOOLOOOOOOOLOOOO"
        db "LLLLLLLLLLLLLLLL"
        db "OOOOOOOLOOOOOOOL"
        db "OOOOOOOLOOOOOOOL"
        db "OOOOOOOLOOOOOOOL"
        db "LLLLLLLLLLLLLLLL"
        db "OOOLOOOOOOOLOOOO"
        db "OOOLOOOOOOOLOOOO"
        db "OOOLOOOOOOOLOOOO"
        db "LLLLLLLLLLLLLLLL"
art_qblock:
        db "LLLLLLLLLLLLLLLL"
        db "LYYYYYYYYYYYYYYL"
        db "LYYYYYYYYYYYYYYL"
        db "LYYYYYLLLLYYYYYL"
        db "LYYYYLLLLLLYYYYL"
        db "LYYYLLYYYYLLYYYL"
        db "LYYYLLYYYYLLYYYL"
        db "LYYYYYYYYYLLYYYL"
        db "LYYYYYYYLLLYYYYL"
        db "LYYYYYYLLLYYYYYL"
        db "LYYYYYYLLYYYYYYL"
        db "LYYYYYYYYYYYYYYL"
        db "LYYYYYYLLYYYYYYL"
        db "LYYYYYYYYYYYYYYL"
        db "LYYYYYYYYYYYYYYL"
        db "LLLLLLLLLLLLLLLL"
art_empty:
        db "LLLLLLLLLLLLLLLL"
        db "LEEEEEEEEEEEEEEL"
        db "LELEEEEEEEEEELEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LEEEEEEEEEEEEEEL"
        db "LELEEEEEEEEEELEL"
        db "LEEEEEEEEEEEEEEL"
        db "LLLLLLLLLLLLLLLL"
art_pipe_tl:
        db "LLLLLLLLLLLLLLLL"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
        db "LPPHHHPPPPPPPPPP"
art_pipe_tr:
        db "LLLLLLLLLLLLLLLL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
        db "PPPPPPPPPPDDDDDL"
art_pipe_bl:
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
        db "ULPPHHHPPPPPPPPP"
art_pipe_br:
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
        db "PPPPPPPPPDDDDDLU"
art_stair:
        db "WWWWWWWWWWWWWWWL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "WEEEEEEEEEEEEEEL"
        db "LLLLLLLLLLLLLLLL"
art_pole:
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
art_pole_top:
        db "UUUUUUUYYUUUUUUU"
        db "UUUUUUYYYYUUUUUU"
        db "UUUUUUUYYUUUUUUU"
        db "UUUUUUWHHUUUUUUU"
        db "UUUUUWWHHUUUUUUU"
        db "UUUUWWWHHUUUUUUU"
        db "UUUWWWWHHUUUUUUU"
        db "UUWWWWWHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
        db "UUUUUUUHHUUUUUUU"
gfx_end:

; ===== LEVEL MAP 60 x 12 (tile codes, see tile table) : row 0 = HUD strip =====
map_orig:
        db 13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13,13        ; row 0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0        ; row 1
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,14,0,0,0        ; row 2
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0,0,0        ; row 3
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0,0,0        ; row 4
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,11,0,0,0,0,0,0,0,11,11,11,11,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,0,0,0,0,0,0,12,0,0,0        ; row 5
        db 0,0,0,0,0,0,0,0,3,2,4,2,3,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2,2,2,0,0,0,0,0,0,3,0,2,2,2,4,0,0,0,0,0,0,10,0,0,12,0,0,0        ; row 6
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,11,0,0,0,0,0,0,0,0,6,7,0,0,0,0,0,0,11,11,11,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,0,0,12,0,0,0        ; row 7
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6,7,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,0,0,12,0,0,0        ; row 8
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,9,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,10,0,0,10,0,0,0        ; row 9
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1        ; row 10
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1        ; row 11
map_work:                               ; working copy (changes during play)
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

; ===== ENEMY TABLE: 10 records x 16 bytes =====
; record: state, active, x_lo, x_hi, y_feet, vx, timer, spare   (all words)
; state 0 empty, 1 Goomba, 2 flat Goomba, 3 Koopa, 4 shell still, 5 shell sliding, 6 mushroom
enemy_init:
        dw 1,0,0xE000,0,160,0xFF80,0,0   ; Goomba 1
        dw 3,0,0x9000,1,160,0xFF40,0,0   ; Koopa 1
        dw 1,0,0xB000,1,160,0xFF80,0,0   ; Goomba 2
        dw 1,0,0x9000,2,160,0xFF80,0,0   ; Goomba 3
        dw 1,0,0xA000,2,160,0xFF80,0,0   ; Goomba 4
        dw 3,0,0xF000,2,160,0xFF40,0,0   ; Koopa 2
        dw 0,0,0,0,0,0,0,0                 ; free slot (mushrooms)
        dw 0,0,0,0,0,0,0,0                 ; free slot (mushrooms)
        dw 0,0,0,0,0,0,0,0                 ; free slot (mushrooms)
        dw 0,0,0,0,0,0,0,0                 ; free slot (mushrooms)
enemies:
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
        dw 0,0,0,0,0,0,0,0
enemies_end:

; =====================================================================
; MODULE 1 : PROGRAM SKELETON AND MAIN LOOP
; =====================================================================
start:
        call InitFont
        call InitGraphicsData
        mov  ax,cs
        add  ax,0x1000                  ; frame buffer = free segment 64 KB above our own
        mov  [bufseg],ax
        call SetVideoMode13
        call SetPalette
        call HookInterrupts
        call NewGame
        xor  ax,ax
        mov  [state],ax                 ; start on the TITLE screen
mainloop:
        mov  ax,[ticks]
ml_wait:cmp  ax,[ticks]                 ; wait until the timer tick changes
        je   ml_wait
        mov  bx,[state]
        shl  bx,1
        call word [bx+state_table]      ; run the handler of the current state
        cmp  word [state],1
        je   ml_next
        mov  word [secs],0              ; the game clock only runs while PLAYING
ml_next:jmp  mainloop

; ---------------------------------------------------------------------
; InitFont : ask the BIOS where the 8x8 ROM font is (INT 10h, AX=1130h)
; In: none   Out: font_seg, font_off   Regs: none changed
InitFont:
        push ax
        push bx
        push cx
        push dx
        push es
        push bp
        mov  ax,0x1130
        mov  bh,3                       ; 8x8 ROM font, characters 0..127
        int  0x10                       ; returns ES:BP
        mov  [font_seg],es
        mov  [font_off],bp
        pop  bp
        pop  es
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        ret

; ---------------------------------------------------------------------
; InitGraphicsData : turn the letters of every sprite/tile into palette numbers
; In: none   Out: sprite data converted in place   Regs: none changed
InitGraphicsData:
        push ax
        push cx
        push dx
        push si
        push di
        push es
        push ds
        pop  es                         ; ES = DS for SCASB
        cld
        mov  si,gfx_start
        mov  dx,gfx_end - gfx_start     ; number of bytes to convert
igd_loop:
        mov  al,[si]
        mov  di,char_map
        mov  cx,17
        repne scasb                     ; look for the letter in char_map
        jne  igd_none
        mov  al,[di+16]                 ; colour_map is the 17 bytes after char_map
        jmp  igd_store
igd_none:
        xor  al,al                      ; unknown letter = transparent
igd_store:
        mov  [si],al
        inc  si
        dec  dx
        jnz  igd_loop
        pop  es
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  ax
        ret

; ---------------------------------------------------------------------
; st_exit : EXIT state - restore everything and return to DOS (only exit path)
st_exit:
        call UnhookInterrupts           ; keyboard + timer vectors and timer rate
        mov  ax,0x0003
        int  0x10                       ; back to text mode
        mov  ax,0x4c00
        int  0x21

; =====================================================================
; MODULE 2 : VIDEO MODE, PALETTE, PIXELS, RECTANGLES
; =====================================================================
; SetVideoMode13 : VGA mode 13h (320 x 200 x 256)   Regs: none changed
SetVideoMode13:
        push ax
        mov  ax,0x0013
        int  0x10
        pop  ax
        ret

; SetPalette : load the 16 custom colours (indexes 16..31) into the VGA DAC
SetPalette:
        push ax
        push cx
        push dx
        push si
        mov  si,pal_table
        mov  cx,16
spal_loop:
        mov  dx,0x3C8
        mov  al,[si]
        out  dx,al                      ; colour number
        inc  dx
        mov  al,[si+1]
        out  dx,al                      ; red
        mov  al,[si+2]
        out  dx,al                      ; green
        mov  al,[si+3]
        out  dx,al                      ; blue
        add  si,4
        loop spal_loop
        pop  si
        pop  dx
        pop  cx
        pop  ax
        ret

; PutPixel(x, y, colour) : one pixel into the frame buffer, clipped
; In: push x ; push y ; push colour      Out: none      Regs: none changed
PutPixel:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push di
        push es
        mov  ax,[bp+8]                  ; x
        cmp  ax,320
        jae  pp_done                    ; unsigned compare also rejects negatives
        mov  bx,[bp+6]                  ; y
        cmp  bx,200
        jae  pp_done
        mov  es,[bufseg]
        mov  di,bx
        mov  cl,8
        shl  di,cl                      ; y * 256
        mov  cl,6
        shl  bx,cl                      ; y * 64
        add  di,bx                      ; y * 320
        add  di,ax                      ; + x
        mov  al,[bp+4]
        mov  [es:di],al
pp_done:pop  es
        pop  di
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  6

; FillRect(x, y, w, h, colour) : filled rectangle, clipped to the screen
; In: push x ; y ; w ; h ; colour        Out: none      Regs: none changed
FillRect:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        push es
        mov  es,[bufseg]
        mov  ax,[bp+12]                 ; x
        mov  dx,ax
        add  dx,[bp+8]                  ; right edge (exclusive)
        cmp  ax,0
        jge  fr_xok
        xor  ax,ax                      ; clip left edge
fr_xok: cmp  dx,320
        jle  fr_rok
        mov  dx,320                     ; clip right edge
fr_rok: sub  dx,ax                      ; visible width
        jle  fr_done
        mov  si,dx                      ; si = width
        mov  bx,[bp+10]                 ; bx = current y
        mov  dx,[bp+6]                  ; dx = rows left
        cld
fr_row: cmp  dx,0
        jle  fr_done
        cmp  bx,0
        jl   fr_next
        cmp  bx,200
        jge  fr_done
        mov  di,bx
        mov  cl,8
        shl  di,cl                      ; y * 256
        push bx
        mov  cl,6
        shl  bx,cl                      ; y * 64
        add  di,bx
        pop  bx
        add  di,ax                      ; + x
        push ax
        mov  al,[bp+4]
        mov  cx,si
        rep  stosb                      ; one row
        pop  ax
fr_next:inc  bx
        dec  dx
        jmp  fr_row
fr_done:pop  es
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  10

; DrawRectList(ptr) : draw records x,y,w,h,colour until w = 0
DrawRectList:
        push bp
        mov  bp,sp
        push ax
        push si
        mov  si,[bp+4]
drl_loop:
        cmp  word [si+4],0
        je   drl_done
        push word [si]
        push word [si+2]
        push word [si+4]
        push word [si+6]
        push word [si+8]
        call FillRect
        add  si,10
        jmp  drl_loop
drl_done:
        pop  si
        pop  ax
        pop  bp
        ret  2

; =====================================================================
; MODULE 5 : FRAME BUFFER
; =====================================================================
; ClearFrame : fill the frame buffer with sky, black HUD strip and black bottom
ClearFrame:
        push ax
        push cx
        push di
        push es
        mov  es,[bufseg]
        cld
        xor  di,di
        mov  ax,0x1010                  ; colour 16 twice = sky
        mov  cx,32000
        rep  stosw
        xor  di,di
        xor  ax,ax
        mov  cx,2560                    ; top 16 rows = HUD strip
        rep  stosw
        mov  di,61440                   ; row 192
        mov  cx,1280                    ; bottom 8 rows stay black
        rep  stosw
        pop  es
        pop  di
        pop  cx
        pop  ax
        ret

; Present : copy the frame buffer to video memory with one block move
Present:
        push ax
        push cx
        push si
        push di
        push ds
        push es
        mov  ax,[bufseg]
        mov  ds,ax
        mov  ax,0xA000
        mov  es,ax
        xor  si,si
        xor  di,di
        mov  cx,32000
        cld
        rep  movsw
        pop  es
        pop  ds
        pop  di
        pop  si
        pop  cx
        pop  ax
        ret

; =====================================================================
; MODULE 4 : SPRITES
; =====================================================================
; DrawSprite(x, y, addr, flags, h) : 16 pixels wide, h rows, colour 0 transparent,
; clipped on all four sides. flags bit 0 = mirror left/right.
; In: push x ; y ; addr ; flags ; h      Out: none      Regs: none changed
DrawSprite:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        push es
        mov  es,[bufseg]
        mov  si,[bp+8]                  ; si = start of current sprite row
        mov  dx,[bp+10]                 ; dx = screen y of current row
        mov  bx,[bp+4]                  ; bx = rows left
dsp_row:cmp  bx,0
        jg   dsp_go
        jmp  dsp_done
dsp_go:         cmp  dx,0
        jl   dsp_next
        cmp  dx,200
        jge  dsp_next
        mov  di,dx
        mov  cl,8
        shl  di,cl
        mov  ax,dx
        mov  cl,6
        shl  ax,cl
        add  di,ax                      ; di = y * 320
        push bx
        push dx
        xor  cx,cx                      ; cx = column 0..15
dsp_pix:mov  bx,[bp+12]
        add  bx,cx                      ; bx = screen x
        cmp  bx,0
        jl   dsp_skip
        cmp  bx,320
        jge  dsp_skip
        mov  dx,cx                      ; source column
        test word [bp+6],1
        jz   dsp_src
        mov  dx,15
        sub  dx,cx                      ; mirrored
dsp_src:push bx
        mov  bx,dx
        mov  al,[si+bx]                 ; pixel
        pop  bx
        cmp  al,0
        je   dsp_skip
        push di
        add  di,bx
        mov  [es:di],al
        pop  di
dsp_skip:
        inc  cx
        cmp  cx,16
        jb   dsp_pix
        pop  dx
        pop  bx
dsp_next:
        add  si,16
        inc  dx
        dec  bx
        jmp  dsp_row
dsp_done:
        pop  es
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  10

; =====================================================================
; MODULE 3 : LEVEL MAP AND TILES
; =====================================================================
; GetTile(px, py) : tile code at a pixel position (signed words)
; Outside the level left/right/top = solid (13), below the map = sky (0)
; In: push px ; push py      Out: AX = tile code      Regs: AX only
GetTile:
        push bp
        mov  bp,sp
        push bx
        push cx
        push dx
        mov  ax,[bp+6]                  ; px
        mov  bx,[bp+4]                  ; py
        cmp  ax,0
        jl   gt_solid
        cmp  ax,960
        jge  gt_solid
        cmp  bx,0
        jl   gt_solid
        cmp  bx,192
        jge  gt_sky
        mov  cl,4
        shr  ax,cl                      ; column
        shr  bx,cl                      ; row
        mov  cx,ax                      ; cx = column
        mov  ax,60
        mul  bx                         ; ax = row * 60
        add  ax,cx
        mov  bx,ax
        mov  al,[map_work+bx]
        xor  ah,ah
        jmp  gt_done
gt_solid:
        mov  ax,13
        jmp  gt_done
gt_sky: xor  ax,ax
gt_done:pop  dx
        pop  cx
        pop  bx
        pop  bp
        ret  4

; SolidAt(px, py) : AX = 1 if the tile at that pixel is solid
SolidAt:
        push bp
        mov  bp,sp
        push bx
        push word [bp+6]
        push word [bp+4]
        call GetTile
        mov  bx,ax
        mov  al,[tile_solid+bx]
        xor  ah,ah
        pop  bx
        pop  bp
        ret  4

; DrawTile(x, y, addr) : opaque 16x16 tile; fast row copy when fully on screen
DrawTile:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        push es
        mov  ax,[bp+8]                  ; x
        cmp  ax,0
        jl   dt_slow
        cmp  ax,304
        jg   dt_slow
        mov  es,[bufseg]
        mov  di,[bp+6]
        mov  cl,8
        shl  di,cl
        mov  bx,[bp+6]
        mov  cl,6
        shl  bx,cl
        add  di,bx
        add  di,ax                      ; di = y*320 + x
        mov  si,[bp+4]
        mov  dx,16
        cld
dt_row: mov  cx,16
        rep  movsb                      ; one tile row
        add  di,304
        dec  dx
        jnz  dt_row
        jmp  dt_done
dt_slow:push ax                         ; partly off screen: clipped sprite routine
        push word [bp+6]
        push word [bp+4]
        xor  ax,ax
        push ax
        mov  ax,16
        push ax
        call DrawSprite
dt_done:pop  es
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  6

; DrawMapTile : draw tile (t_col, t_row) at screen x = t_x   (uses the t_ variables)
DrawMapTile:
        push ax
        push bx
        push cx
        push dx
        push si
        mov  al,[t_row]
        mov  dl,60
        mul  dl                         ; ax = row * 60
        add  ax,[t_col]
        mov  bx,ax
        mov  al,[map_work+bx]           ; al = tile code
        cmp  al,0
        je   dmt_done
        cmp  al,13
        je   dmt_done
        cmp  al,11
        je   dmt_coin
        xor  ah,ah
        mov  bx,ax
        shl  bx,1
        mov  si,[tile_art+bx]
        cmp  si,0
        je   dmt_done
        push word [t_x]
        mov  ax,[t_row]
        mov  cl,4
        shl  ax,cl
        push ax
        push si
        call DrawTile
        jmp  dmt_done
dmt_coin:
        push word [t_x]
        mov  ax,[t_row]
        mov  cl,4
        shl  ax,cl
        push ax
        mov  ax,spr_coin
        push ax
        xor  ax,ax
        push ax
        mov  ax,16
        push ax
        call DrawSprite
dmt_done:
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        ret

; DrawMap : draw the visible tile columns (21 columns, pixel scrolling)
DrawMap:
        push ax
        push bx
        push cx
        mov  ax,[cam]
        mov  cl,4
        shr  ax,cl
        mov  [t_col],ax                 ; first visible column = camera / 16
        mov  ax,[cam]
        and  ax,15
        xor  bx,bx
        sub  bx,ax
        mov  [t_x],bx                   ; screen x of first column = -(camera mod 16)
        mov  bx,21                      ; columns to draw
dm_col: cmp  word [t_col],60
        jae  dm_next
        mov  word [t_row],1             ; row 0 is the HUD
dm_row: call DrawMapTile
        inc  word [t_row]
        cmp  word [t_row],12
        jae  dm_next
        jmp  dm_row
dm_next:inc  word [t_col]
        add  word [t_x],16
        dec  bx
        jnz  dm_col
        pop  cx
        pop  bx
        pop  ax
        ret

; ResetMap : copy the original map over the working map with one block move
ResetMap:
        push cx
        push si
        push di
        push es
        push ds
        pop  es
        cld
        mov  si,map_orig
        mov  di,map_work
        mov  cx,720
        rep  movsb
        pop  es
        pop  di
        pop  si
        pop  cx
        ret

; =====================================================================
; DRAWING THE GAME WORLD
; =====================================================================
; DrawHero : correct form and pose, mirrored when facing left, blinking when invulnerable
DrawHero:
        push ax
        push bx
        push dx
        cmp  word [h_hidden],0
        jne  dh_done
        test word [h_inv],2
        jnz  dh_done                    ; blink: skip every second pair of frames
        xor  bx,bx                      ; pose 0 = stand
        cmp  word [h_ground],0
        jne  dh_ground
        mov  bx,2                       ; jump pose
        jmp  dh_form
dh_ground:
        cmp  word [hvx],0
        je   dh_form
        test word [anim],4
        jz   dh_form
        mov  bx,1                       ; run pose
dh_form:cmp  word [h_hp],2
        jne  dh_small
        add  bx,3
dh_small:
        shl  bx,1
        mov  bx,[hero_sprites+bx]
        call GetHeroX
        sub  ax,[cam]
        push ax                         ; x on screen
        call HeroHeight
        mov  dx,ax
        call GetHeroY
        sub  ax,dx
        push ax                         ; y = feet - height
        push bx
        push word [h_face]
        push dx
        call DrawSprite
dh_done:pop  dx
        pop  bx
        pop  ax
        ret

; DrawEntities : enemies, shells, mushrooms and the popping coin
DrawEntities:
        push ax
        push bx
        push si
        mov  si,enemies
de_loop:mov  bx,[si]
        cmp  bx,0
        je   de_skip
        cmp  word [si+2],0
        je   de_skip
        jmp  de_go
de_skip:jmp  de_next
de_go:
        mov  al,[si+5]
        mov  ah,[si+6]
        sub  ax,[cam]                   ; screen x
        cmp  ax,-16
        jle  de_next
        cmp  ax,320
        jl   de_vis
        jmp  de_next
de_vis: shl  bx,1
        mov  bx,[ent_sprite+bx]
        push ax                         ; x
        mov  ax,[si+8]
        sub  ax,16
        push ax                         ; y
        push bx                         ; sprite
        xor  ax,ax
        cmp  word [si],1
        jne  de_dir
        mov  ax,[anim]
        shr  ax,1
        shr  ax,1
        shr  ax,1
        and  ax,1                       ; Goomba feet swap every 8 frames
        jmp  de_flag
de_dir: cmp  word [si+10],0
        jle  de_flag
        mov  ax,1                       ; art faces left, mirror when moving right
de_flag:push ax
        mov  ax,16
        push ax
        call DrawSprite
de_next:add  si,16
        cmp  si,enemies_end
        jae  de_after
        jmp  de_loop
de_after:
        cmp  word [pop_timer],0
        je   de_done
        mov  ax,[pop_x]
        sub  ax,[cam]
        push ax
        mov  ax,12
        sub  ax,[pop_timer]
        shl  ax,1
        mov  bx,[pop_y]
        sub  bx,ax
        push bx
        mov  ax,spr_coin
        push ax
        xor  ax,ax
        push ax
        mov  ax,16
        push ax
        call DrawSprite
de_done:pop  si
        pop  bx
        pop  ax
        ret

; RenderGame : steps 9 and 10 - clear, draw everything into the buffer, copy to screen
RenderGame:
        call ClearFrame
        call DrawMap
        call DrawEntities
        call DrawHero
        call DrawHUD
        call Present
        ret

