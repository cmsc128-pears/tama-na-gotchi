%ifndef PET_INC
%define PET_INC

; stat limits
%define STAT_MIN     0
%define STAT_MAX     100
%define STAT_START   80

; offsets inside the pet block (each is a dword)
%define PET_FULLNESS  0
%define PET_ENERGY    4
%define PET_HAPPINESS 8
%define PET_ACTIVITY  12
%define PET_SIZE      16

; moods
%define MOOD_IDLE     0
%define MOOD_HAPPY    1
%define MOOD_HUNGRY   2
%define MOOD_TIRED    3
%define MOOD_SLEEPING 4
%define MOOD_EATING   5
%define MOOD_SAD      6
%define MOOD_PLAYING  7
%define MOOD_COUNT    8

; action IDs
%define ACTION_NONE   0
%define ACTION_FEED   1
%define ACTION_PLAY   2
%define ACTION_SLEEP  3

; mood thresholds
%define LOW_THRESHOLD  30
%define HIGH_THRESHOLD 70

; keys
%define KEY_FEED  'f'
%define KEY_PLAY  'p'
%define KEY_SLEEP 's'
%define KEY_QUIT  'q'
%define KEY_RESET 'r'



; event ids returned by events_tick
%define EVENT_NONE               0
%define EVENT_SICKNESS           1
%define EVENT_TANTRUM            2

; Calling convention (cdecl):
;   return value in EAX
;   routines must preserve EBX, ESI, EDI, EBP
; state.asm provides: pet (PET_SIZE bytes), state_init,
;   state_feed, state_play, state_sleep, state_tick

%endif