; =====================================================================
; Expression Evaluator - infix to postfix, then evaluate with a stack
; Single code file (32-bit x86, MASM + Irvine32) - coloured console UI
; GitHub repository: <paste your GitHub repository link here>
; Members: <Member 1 name / roll no> , <Member 2 name / roll no>
; Course / University: <course> / <university>
; =====================================================================
INCLUDE Irvine32.inc
.686                                ; needed for CMOVcc (CMOVG / CMOVE)

; ---------------------------------------------------------------------
; Win32 prototypes and constants. IFNDEF skips anything Irvine32.inc
; already declares, so nothing is defined twice.
; ---------------------------------------------------------------------
IFNDEF GetAsyncKeyState
GetAsyncKeyState PROTO, vKey:SDWORD
ENDIF
IFNDEF CreateFileA
CreateFileA PROTO, lpFileName:PTR BYTE, dwDesiredAccess:DWORD, dwShareMode:DWORD, lpSecurityAttributes:DWORD, dwCreationDisposition:DWORD, dwFlagsAndAttributes:DWORD, hTemplateFile:DWORD
ENDIF
IFNDEF ReadConsoleInputA
ReadConsoleInputA PROTO, hConsoleInput:DWORD, lpBuffer:PTR BYTE, nLength:DWORD, lpNumberOfEventsRead:PTR DWORD
ENDIF
IFNDEF GetTickCount
GetTickCount PROTO
ENDIF
IFNDEF Sleep
Sleep PROTO, dwMilliseconds:DWORD
ENDIF

IFNDEF STD_INPUT_HANDLE
STD_INPUT_HANDLE = -10
ENDIF
IFNDEF STD_OUTPUT_HANDLE
STD_OUTPUT_HANDLE = -11
ENDIF
IFNDEF VK_ESCAPE
VK_ESCAPE = 1Bh
ENDIF
IFNDEF GENERIC_WRITE
GENERIC_WRITE = 40000000h
ENDIF
IFNDEF GENERIC_READ
GENERIC_READ = 80000000h
ENDIF
IFNDEF CREATE_ALWAYS
CREATE_ALWAYS = 2
ENDIF
IFNDEF FILE_ATTRIBUTE_NORMAL
FILE_ATTRIBUTE_NORMAL = 80h
ENDIF
IFNDEF INPUT_RECORD                 ; Win32 console input record (20 bytes)
INPUT_RECORD STRUCT
    EventType WORD ?
    padding   WORD ?
    eventData BYTE 16 DUP(?)
INPUT_RECORD ENDS
ENDIF


; =====================================================================
; expr.inc - shared definitions for the Expression Evaluator project
; GitHub repository: <paste your GitHub repository link here>
; Members: <Member 1 name / roll no> , <Member 2 name / roll no>
; Course / University: <course> / <university>
; =====================================================================
; Constants, structures, union, macros and procedure prototypes.
; =====================================================================


; ---------- conditional assembly: set DEBUG_MODE to 1 for extra prints
DEBUG_MODE   = 0
; ---------- conditional assembly: set ENABLE_COLOR to 0 for plain text
ENABLE_COLOR = 1

MAX_EXPR    = 128           ; maximum characters in one expression
MAX_POSTFIX = 256           ; maximum characters in postfix text
HISTORY_MAX = 20            ; maximum history entries kept
MENU_WIDTH  = 40            ; width of one menu string (2-D string array)
TREE_MAX    = 64            ; maximum expression-tree nodes
MAX_POWER   = 1000          ; largest exponent (limits PowerRec recursion)

; ---------- token kinds
TOKEN_NUMBER   = 1
TOKEN_VARIABLE = 2
TOKEN_OPERATOR = 3
TOKEN_LPAREN   = 4
TOKEN_RPAREN   = 5

; ---------- colours (Irvine32 names: foreground + background * 16)
COLOR_NORMAL  = lightGray    + (black * 16)
COLOR_BANNER  = black        + (cyan * 16)      ; title bar
COLOR_TITLE   = lightCyan    + (black * 16)     ; headings
COLOR_MENU    = white        + (black * 16)     ; menu items
COLOR_PROMPT  = yellow       + (black * 16)     ; questions to the user
COLOR_INPUT   = white        + (black * 16)     ; what the user types
COLOR_INFO    = gray         + (black * 16)     ; labels and extra details
COLOR_POSTFIX = lightCyan    + (black * 16)     ; postfix text
COLOR_OK      = lightGreen   + (black * 16)     ; results and success
COLOR_VALUE   = yellow       + (black * 16)     ; numbers in tables
COLOR_ACCENT  = lightMagenta + (black * 16)     ; random / FPU / tree labels
COLOR_ERROR   = lightRed     + (black * 16)     ; errors

; ---------- structure: one history record (array of structures)
HistoryEntry STRUCT
    exprText    BYTE 64 DUP(0)      ; infix expression typed by user
    postfixText BYTE 64 DUP(0)      ; postfix form, e.g. "3 4 2 * +"
    result      SDWORD 0            ; evaluated result
    ticks       DWORD 0             ; GetTickCount time of evaluation
HistoryEntry ENDS

; ---------- structure: one expression-tree node (for BFS / DFS)
TreeNode STRUCT
    valueText BYTE 16 DUP(0)        ; number, variable or operator text
    leftIdx   SDWORD -1             ; index of left child, -1 = none
    rightIdx  SDWORD -1             ; index of right child, -1 = none
TreeNode ENDS

; ---------- union: same 4 bytes read as integer or as float
NumberValue UNION
    intVal   SDWORD ?
    floatVal REAL4 ?
    byteVal  BYTE 4 DUP(?)
NumberValue ENDS

; ---------- macros
mPrintString MACRO textLabel
    push edx
    mov  edx, OFFSET textLabel
    call WriteString
    pop  edx
ENDM

mNewLine MACRO
    call Crlf
ENDM

mPrintInt MACRO value
    push eax
    mov  eax, value
    call WriteInt
    pop  eax
ENDM

; Print a string only in debug builds (conditional assembly)
mDebugPrint MACRO textLabel
    IF DEBUG_MODE
        mPrintString textLabel
        mNewLine
    ENDIF
ENDM

; Change the text colour (conditional assembly: nothing if ENABLE_COLOR = 0)
mSetColor MACRO colorValue
    IF ENABLE_COLOR
        push eax
        mov  eax, colorValue
        call SetTextColor
        pop  eax
    ENDIF
ENDM

; Print a string in a colour, then return to the normal colour
mPrintColor MACRO textLabel, colorValue
    mSetColor colorValue
    mPrintString textLabel
    mSetColor COLOR_NORMAL
ENDM

; ---------- procedure prototypes (PROTO)
; parser.asm
ConvertInfixToPostfix PROTO
ValidateExpression    PROTO
GetPrecedence         PROTO, opChar:BYTE
; evaluator.asm
EvaluatePostfix       PROTO
PowerRec              PROTO, baseVal:SDWORD, expVal:SDWORD
AverageHistoryFPU     PROTO
BuildTreeAndTraverse  PROTO
; history.asm
AddHistory            PROTO
ShowHistory           PROTO
SortHistoryByResult   PROTO
SearchHistory         PROTO, targetResult:SDWORD
SaveHistoryToFile     PROTO
; utils.asm
PrintMenu             PROTO
ClearBuffer           PROTO, bufPtr:PTR BYTE, bufSize:DWORD
CopyString            PROTO, srcPtr:PTR BYTE, dstPtr:PTR BYTE, strLen:DWORD
ChecksumString        PROTO, strPtr:PTR BYTE
NextRandomLCG         PROTO
IsDigitChar           PROTO, chVal:BYTE
IsAlphaChar           PROTO, chVal:BYTE
StrLengthSCASB        PROTO
WaitKey               PROTO


; ================= main.asm =================
; =====================================================================
; Expression Evaluator - infix to postfix, then evaluate with a stack
; GitHub repository: <paste your GitHub repository link here>
; Members: <Member 1 name / roll no> , <Member 2 name / roll no>
; Course / University: <course> / <university>
;
; Member 1 responsibility: main menu, input, parser (infix -> postfix)
; Member 2 responsibility: evaluator, history, file I/O, tree traversal
;
; Build: Visual Studio / MASM + Irvine32, 32-bit
; =====================================================================

.data
; ---------- shared buffers
inputBuffer   BYTE MAX_EXPR DUP(0)
postfixBuffer BYTE MAX_POSTFIX DUP(0)
variables     SDWORD 26 DUP(0)          ; values of A..Z, indexed addressing
historyArray  HistoryEntry HISTORY_MAX DUP(<>)   ; array of structures
historyCount  DWORD 0
lastResult    SDWORD 0
lastError     DWORD 0                   ; 0 = ok, 1 = error, 2 = division by zero

; ---------- strings
titleText   BYTE "   === Expression Evaluator (x86 Assembly) ===   ",0
promptExpr  BYTE "Enter expression (e.g. (3+4)*2 , A*2+1 , 2^3^2): ",0
promptVar   BYTE "Variable letter (A-Z): ",0
promptVal   BYTE "Value: ",0
promptChoice BYTE "Choice: ",0
msgPostfix  BYTE "Postfix : ",0
msgResult   BYTE "Result  : ",0
msgError    BYTE "Error: invalid expression. Check brackets / operators.",0
msgDivZero  BYTE "Error: division by zero.",0
msgBadChoice BYTE "Invalid choice. Please enter a number from 0 to 7.",0
msgBadVar   BYTE "Error: the variable must be a letter from A to Z.",0
msgVarSet   BYTE "Stored: ",0
msgEquals   BYTE " = ",0
msgSaved    BYTE "History saved to history.txt",0
msgBye      BYTE "Goodbye.",0
msgRandom   BYTE "Random expression: ",0
msgAvg      BYTE "Average of history results (FPU): ",0
msgChecksum BYTE "Expression checksum (rotate/shift): ",0
msgTicks    BYTE "Evaluation time (ms): ",0

; 2-D array of strings: each menu line is MENU_WIDTH bytes wide.
; Base-index addressing reads line i as menuStrings + i*MENU_WIDTH.
menuStrings BYTE "1. Evaluate expression",0
            BYTE MENU_WIDTH-23 DUP(0)
            BYTE "2. Set variable A-Z",0
            BYTE MENU_WIDTH-20 DUP(0)
            BYTE "3. Show history (sorted by result)",0
            BYTE MENU_WIDTH-35 DUP(0)
            BYTE "4. Search history by result",0
            BYTE MENU_WIDTH-28 DUP(0)
            BYTE "5. Random expression",0
            BYTE MENU_WIDTH-21 DUP(0)
            BYTE "6. Expression tree BFS / DFS",0
            BYTE MENU_WIDTH-29 DUP(0)
            BYTE "7. Save history to file",0
            BYTE MENU_WIDTH-24 DUP(0)
            BYTE "0. Exit",0
            BYTE MENU_WIDTH-8 DUP(0)
MENU_LINES = 8

; sample expressions used by the random option (2-D string array)
sampleExprs BYTE "3+4*2",0, 27 DUP(0)
            BYTE "(3+4)*2",0, 25 DUP(0)
            BYTE "2^3^2",0, 27 DUP(0)
            BYTE "100-(20+30)/5",0, 19 DUP(0)
            BYTE "((2+3)*(4-1))^2",0, 17 DUP(0)
SAMPLE_COUNT = 5
SAMPLE_WIDTH = 33

choice DWORD ?
homePos COORD <0,0>
startTicks DWORD ?
varLetter BYTE ?
varValue SDWORD ?

.code
main PROC
    call Randomize                  ; Irvine32: seed random generator
    call Clrscr                     ; start on a clean screen
    INVOKE GetStdHandle, STD_OUTPUT_HANDLE
    ; move cursor to top-left (row 0, col 0 packed in one DWORD)
    INVOKE SetConsoleCursorPosition, eax, homePos
    mSetColor COLOR_BANNER
    mPrintString titleText
    mSetColor COLOR_NORMAL
    mNewLine

menuLoop:
    call PrintMenu                  ; menu-driven procedure (utils.asm)
    mSetColor COLOR_PROMPT
    mPrintString promptChoice
    mSetColor COLOR_INPUT
    call ReadInt
    mov  choice, eax
    mSetColor COLOR_NORMAL

    ; non-blocking ESC check (Win32) - also menu choice 0 exits
    INVOKE GetAsyncKeyState, VK_ESCAPE
    TEST eax, 8000h
    JNE  exitProgram

    cmp  choice, 0
    JE   exitProgram
    cmp  choice, 1
    JE   doEvaluate
    cmp  choice, 2
    JE   doSetVariable
    cmp  choice, 3
    JE   doHistory
    cmp  choice, 4
    JE   doSearch
    cmp  choice, 5
    JE   doRandom
    cmp  choice, 6
    JE   doTree
    cmp  choice, 7
    JE   doSave
    ; input validation: anything else is rejected
    mPrintColor msgBadChoice, COLOR_ERROR
    mNewLine
    JMP  menuLoop

doEvaluate:
    call EvaluateOneExpression
    JMP  menuLoop

doSetVariable:
    call SetVariable
    JMP  menuLoop

doHistory:
    call SortHistoryByResult
    call ShowHistory
    call AverageHistoryFPU          ; FPU average of results
    call WaitKey                    ; Win32 ReadConsoleInput wait
    JMP  menuLoop

doSearch:
    call SearchHistoryMenu
    JMP  menuLoop

doRandom:
    call RandomExpression
    JMP  menuLoop

doTree:
    call BuildTreeAndTraverse       ; BFS queue + DFS stack on the tree
    JMP  menuLoop

doSave:
    call SaveHistoryToFile          ; Win32 CreateFile / WriteFile
    mPrintColor msgSaved, COLOR_OK
    mNewLine
    JMP  menuLoop

exitProgram:
    mPrintColor msgBye, COLOR_TITLE
    mNewLine
    mov  eax, 300
    call Delay                      ; Irvine32 timing
    INVOKE Sleep, 100               ; Win32 timing
    INVOKE ExitProcess, 0
main ENDP

; ---------------------------------------------------------------------
; EvaluateOneExpression: read infix, convert, evaluate, save history
; Uses stack frame locals (ENTER/LEAVE), PUSH/POP, GetTickCount timing
; ---------------------------------------------------------------------
EvaluateOneExpression PROC USES eax ebx ecx edx
    ENTER 8, 0                      ; local variables on the stack frame
    mov  lastError, 0               ; forget the error from the last run
    ; clear buffers with REP STOSB (utils.asm)
    INVOKE ClearBuffer, ADDR inputBuffer, MAX_EXPR
    INVOKE ClearBuffer, ADDR postfixBuffer, MAX_POSTFIX

    mSetColor COLOR_PROMPT
    mPrintString promptExpr
    mSetColor COLOR_INPUT
    mov  edx, OFFSET inputBuffer
    mov  ecx, MAX_EXPR - 1
    call ReadString                 ; Irvine32 input
    mSetColor COLOR_NORMAL
    cmp  eax, 0
    JE   evalError                  ; empty input is invalid

    call ValidateExpression         ; bracket / character validation
    cmp  lastError, 0
    JNE  evalError

    INVOKE GetTickCount
    mov  startTicks, eax

    call ConvertInfixToPostfix      ; shunting-yard (parser.asm)
    cmp  lastError, 0
    JNE  evalError

    mPrintColor msgPostfix, COLOR_INFO
    mPrintColor postfixBuffer, COLOR_POSTFIX
    mNewLine

    call EvaluatePostfix            ; stack evaluation (evaluator.asm)
    cmp  lastError, 0
    JNE  evalError

    mPrintColor msgResult, COLOR_INFO
    mSetColor COLOR_OK
    mov  eax, lastResult
    call WriteInt
    mSetColor COLOR_NORMAL
    mNewLine

    ; checksum demo: shifts / rotates / logical ops (utils.asm)
    INVOKE ChecksumString, ADDR inputBuffer
    mov  ebx, eax
    mSetColor COLOR_INFO
    mPrintString msgChecksum
    mov  eax, ebx
    call WriteHex
    mNewLine

    INVOKE GetTickCount
    sub  eax, startTicks            ; SUB: elapsed milliseconds
    mPrintString msgTicks
    call WriteDec
    mSetColor COLOR_NORMAL
    mNewLine

    call AddHistory                 ; save into array of structures
    LEAVE
    ret

evalError:
    cmp  lastError, 2               ; 2 = division by zero
    JE   divZeroError
    mPrintColor msgError, COLOR_ERROR
    JMP  errorShown
divZeroError:
    mPrintColor msgDivZero, COLOR_ERROR
errorShown:
    mNewLine
    LEAVE
    ret
EvaluateOneExpression ENDP

; ---------------------------------------------------------------------
; SetVariable: read a letter A-Z and a value, store in variables[]
; Scaled index addressing: variables[letter * 4]
; ---------------------------------------------------------------------
SetVariable PROC USES eax ebx ecx edx
    mSetColor COLOR_PROMPT
    mPrintString promptVar
    mSetColor COLOR_INPUT
    call ReadChar                   ; Irvine32 (no echo)
    call WriteChar                  ; echo it
    mSetColor COLOR_NORMAL
    mNewLine
    ; convert to upper case with AND mask: 'a'..'z' -> 'A'..'Z'
    AND  al, 0DFh
    cmp  al, 'A'
    JL   varError
    cmp  al, 'Z'
    JG   varError
    mov  varLetter, al

    mSetColor COLOR_PROMPT
    mPrintString promptVal
    mSetColor COLOR_INPUT
    call ReadInt
    mov  varValue, eax
    mSetColor COLOR_NORMAL

    movzx ebx, varLetter
    sub  ebx, 'A'                   ; index 0..25
    mov  eax, varValue
    mov  variables[ebx*4], eax      ; scaled index addressing

    mSetColor COLOR_OK              ; confirm, e.g. "Stored: A = +5"
    mPrintString msgVarSet
    mov  al, varLetter
    call WriteChar
    mPrintString msgEquals
    mov  eax, varValue
    call WriteInt
    mSetColor COLOR_NORMAL
    mNewLine
    ret
varError:
    mPrintColor msgBadVar, COLOR_ERROR
    mNewLine
    ret
SetVariable ENDP

; ---------------------------------------------------------------------
; SearchHistoryMenu: read target result, call SearchHistory (INVOKE)
; ---------------------------------------------------------------------
SearchHistoryMenu PROC USES eax edx
    LOCAL target:SDWORD             ; stack-frame local variable
    mSetColor COLOR_PROMPT
    mPrintString promptVal
    mSetColor COLOR_INPUT
    call ReadInt
    mov  target, eax
    mSetColor COLOR_NORMAL
    INVOKE SearchHistory, target    ; parameter passed on the stack
    ret
SearchHistoryMenu ENDP

; ---------------------------------------------------------------------
; RandomExpression: pick a sample with Irvine RandomRange, and also
; advance our own LCG generator (utils.asm) to show both methods.
; ---------------------------------------------------------------------
RandomExpression PROC USES eax ebx ecx edx esi edi
    call NextRandomLCG              ; our own linear congruential generator
    mov  eax, SAMPLE_COUNT
    call RandomRange                ; Irvine32: 0 .. SAMPLE_COUNT-1
    ; copy sampleExprs[eax] into inputBuffer (base-index addressing)
    mov  ebx, SAMPLE_WIDTH
    MUL  ebx                        ; eax = index * SAMPLE_WIDTH
    lea  esi, sampleExprs
    add  esi, eax                   ; indirect addressing
    lea  edi, inputBuffer
    INVOKE CopyString, esi, edi, SAMPLE_WIDTH   ; REP MOVSB inside utils.asm

    mPrintColor msgRandom, COLOR_ACCENT
    mPrintColor inputBuffer, COLOR_INPUT
    mNewLine
    ; evaluate it through the normal path (convert + evaluate + history)
    INVOKE ClearBuffer, ADDR postfixBuffer, MAX_POSTFIX
    call ConvertInfixToPostfix
    cmp  lastError, 0
    JNE  randomError
    mPrintColor msgPostfix, COLOR_INFO
    mPrintColor postfixBuffer, COLOR_POSTFIX
    mNewLine
    call EvaluatePostfix
    cmp  lastError, 0
    JNE  randomError
    mPrintColor msgResult, COLOR_INFO
    mSetColor COLOR_OK
    mov  eax, lastResult
    call WriteInt
    mSetColor COLOR_NORMAL
    mNewLine
    call AddHistory
    ret
randomError:
    mPrintColor msgError, COLOR_ERROR
    mNewLine
    ret
RandomExpression ENDP


; ================= parser.asm =================
; =====================================================================
; parser.asm - Member 1
; ValidateExpression and ConvertInfixToPostfix (shunting-yard).
; Operators: + - * / % ^ and unary minus written as ~ in postfix.
; Precedence: ~ = 4, ^ = 3, * / % = 2, + - = 1. ^ and ~ are
; right-associative, the others are left-associative.
; =====================================================================


.data
opStack   BYTE 64 DUP(0)            ; explicit operator stack (array)
opTop     SDWORD -1                 ; index of top, -1 = empty
prevKind  DWORD 0                   ; 0 start, 1 value, 2 operator, 3 '('
msgBadChar BYTE "Invalid character in expression.",0
; 2-D array of numbers: each row is (operator, precedence)
precedenceTable BYTE '+',1, '-',1, '*',2, '/',2, '%',2, '^',3, '~',4
PREC_ROWS = 7

.code
; ---------------------------------------------------------------------
; GetPrecedence: parameter on stack, result in EAX
; ---------------------------------------------------------------------
GetPrecedence PROC USES ebx ecx, opChar:BYTE
    lea  ebx, precedenceTable       ; table base (loaded once)
    xor  ecx, ecx                   ; row index = 0
precLoop:
    cmp  ecx, PREC_ROWS
    JGE  precNotFound
    mov  al, [ebx + ecx*2]          ; base-index, scaled: row operator
    cmp  al, opChar
    JE   precFound
    INC  ecx
    JMP  precLoop
precFound:
    movzx eax, BYTE PTR [ebx + ecx*2 + 1]   ; precedence value
    ret
precNotFound:
    xor  eax, eax                   ; XOR: clear register, precedence 0
    ret
GetPrecedence ENDP

; ---------------------------------------------------------------------
; ValidateExpression: brackets balanced, only allowed characters.
; Uses LODSB, JECXZ, BT / BTS / TEST bit masks.
; Sets lastError = 1 on any problem.
; ---------------------------------------------------------------------
ValidateExpression PROC USES eax ebx ecx edx esi
    mov  lastError, 0
    lea  esi, inputBuffer           ; LEA: load address of input
    cld
    xor  ebx, ebx                   ; bracket depth = 0
    xor  ecx, ecx                   ; character count = 0

validateLoop:
    LODSB                           ; AL = next char, ESI++ (string primitive)
    cmp  al, 0
    JE   validateEnd
    INC  ecx

    cmp  al, '('
    JE   openBracket
    cmp  al, ')'
    JE   closeBracket

    ; allowed characters test with a bit mask in EDX
    ; bit 0 = digit, bit 1 = letter, bit 2 = operator
    xor  edx, edx
    cmp  al, '0'
    JL   checkLetter
    cmp  al, '9'
    JG   checkLetter
    BTS  edx, 0                     ; set bit 0: digit found
    JMP  charOk
checkLetter:
    mov  ah, al
    AND  ah, 0DFh                   ; to upper case with AND mask
    cmp  ah, 'A'
    JL   checkOperator
    cmp  ah, 'Z'
    JG   checkOperator
    BTS  edx, 1                     ; set bit 1: letter found
    JMP  charOk
checkOperator:
    cmp  al, '+'
    JE   opFound
    cmp  al, '-'
    JE   opFound
    cmp  al, '*'
    JE   opFound
    cmp  al, '/'
    JE   opFound
    cmp  al, '%'
    JE   opFound
    cmp  al, '^'
    JE   opFound
    cmp  al, ' '
    JE   validateLoop               ; spaces are allowed
    JMP  validateBad
opFound:
    BTS  edx, 2                     ; set bit 2: operator found
charOk:
    BT   edx, 2                     ; BT: operator bit?
    JC   validateLoop
    TEST edx, 00000011b             ; TEST: digit or letter bit?
    JNZ  validateLoop
    JMP  validateBad

openBracket:
    INC  ebx
    JMP  validateLoop
closeBracket:
    DEC  ebx
    cmp  ebx, 0
    JL   validateBad                ; more ')' than '('
    JMP  validateLoop

validateEnd:
    JECXZ validateBad               ; empty expression
    cmp  ebx, 0
    JNE  validateBad                ; brackets not balanced
    ret
validateBad:
    mov  lastError, 1
    ret
ValidateExpression ENDP

; ---------------------------------------------------------------------
; ConvertInfixToPostfix: shunting-yard algorithm.
; Reads inputBuffer, writes space-separated postfix to postfixBuffer.
; Example: (3+4)*2  ->  "3 4 + 2 *"
; Uses PUSH/POP, indexed addressing, STOSB.
; ---------------------------------------------------------------------
ConvertInfixToPostfix PROC USES eax ebx ecx edx esi edi
    LOCAL curOp:BYTE, topOp:BYTE
    mov  lastError, 0
    mov  opTop, -1
    mov  prevKind, 0
    lea  esi, inputBuffer
    lea  edi, postfixBuffer
    cld

scanLoop:
    LODSB                           ; next character
    cmp  al, 0
    JE   flushStack
    cmp  al, ' '
    JE   scanLoop

    ; ---- number: copy all digits, then a space
    cmp  al, '0'
    JL   checkAlpha
    cmp  al, '9'
    JG   checkAlpha
numberLoop:
    STOSB                           ; write digit to postfix
    LODSB
    cmp  al, '0'
    JL   numberDone
    cmp  al, '9'
    JG   numberDone
    JMP  numberLoop
numberDone:
    DEC  esi                        ; step back: char is not part of number
    mov  al, ' '
    STOSB
    mov  prevKind, 1
    JMP  scanLoop

checkAlpha:
    mov  ah, al
    AND  ah, 0DFh
    cmp  ah, 'A'
    JL   checkParen
    cmp  ah, 'Z'
    JG   checkParen
    mov  al, ah                     ; store variable as upper-case letter
    STOSB
    mov  al, ' '
    STOSB
    mov  prevKind, 1
    JMP  scanLoop

checkParen:
    cmp  al, '('
    JE   pushParen
    cmp  al, ')'
    JE   popToParen
    JMP  operatorChar

pushParen:
    INC  opTop
    mov  ebx, opTop
    mov  opStack[ebx], '('          ; indexed addressing
    mov  prevKind, 3
    JMP  scanLoop

popToParen:
    cmp  opTop, 0
    JL   convertError
    mov  ebx, opTop
    mov  al, opStack[ebx]
    DEC  opTop
    cmp  al, '('
    JE   parenDone
    STOSB
    mov  al, ' '
    STOSB
    JMP  popToParen
parenDone:
    mov  prevKind, 1
    JMP  scanLoop

operatorChar:
    ; unary minus? '-' at start, after '(' or after another operator
    cmp  al, '-'
    JNE  normalOp
    cmp  prevKind, 1
    JE   normalOp
    mov  al, '~'                    ; unary minus token
normalOp:
    mov  curOp, al

    ; pop operators with higher precedence (or equal, if left-assoc)
popHigher:
    cmp  opTop, 0
    JL   pushCurrent
    mov  ebx, opTop
    mov  al, opStack[ebx]
    cmp  al, '('
    JE   pushCurrent
    mov  topOp, al
    INVOKE GetPrecedence, topOp
    mov  edx, eax                   ; precedence of stack top
    INVOKE GetPrecedence, curOp
    cmp  edx, eax
    JG   popTopOp                   ; top binds tighter: pop it
    JL   pushCurrent
    ; equal precedence: pop only for left-associative operators
    cmp  curOp, '^'
    JE   pushCurrent                ; ^ is right-associative
    cmp  curOp, '~'
    JE   pushCurrent
popTopOp:
    mov  ebx, opTop
    mov  al, opStack[ebx]
    DEC  opTop
    STOSB
    mov  al, ' '
    STOSB
    JMP  popHigher

pushCurrent:
    INC  opTop
    mov  ebx, opTop
    mov  al, curOp
    mov  opStack[ebx], al
    mov  prevKind, 2
    JMP  scanLoop

flushStack:
    cmp  opTop, 0
    JL   convertDone
    mov  ebx, opTop
    mov  al, opStack[ebx]
    DEC  opTop
    cmp  al, '('
    JE   convertError
    STOSB
    mov  al, ' '
    STOSB
    JMP  flushStack

convertDone:
    mov  BYTE PTR [edi], 0          ; null-terminate postfix text
    ret
convertError:
    mov  lastError, 1
    mov  BYTE PTR [edi], 0
    ret
ConvertInfixToPostfix ENDP


; ================= evaluator.asm =================
; =====================================================================
; evaluator.asm - Member 2
; EvaluatePostfix (explicit value stack), recursive PowerRec,
; FPU average, and expression-tree BFS / DFS traversal.
; =====================================================================


.data
valueStack SDWORD 64 DUP(0)         ; explicit stack for evaluation
valueTop   SDWORD -1
treeNodes  TreeNode TREE_MAX DUP(<>) ; array of structures
treeCount  DWORD 0
nodeStack  SDWORD TREE_MAX DUP(0)   ; stack of node indices (DFS / build)
queueArray SDWORD TREE_MAX DUP(0)   ; queue of node indices (BFS)
msgBFS     BYTE "Tree BFS order: ",0
msgDFS     BYTE "Tree DFS order: ",0
msgNoHist  BYTE "No history yet.",0
msgNoTree  BYTE "Evaluate an expression first (option 1 or 5).",0
avgValue   REAL4 0.0
sumValue   SDWORD 0
countValue SDWORD 0

.code
; ---------------------------------------------------------------------
; PushValue / PopValue helpers (parameters in EAX, result in EAX)
; ---------------------------------------------------------------------
PushValue PROC USES ebx
    INC  valueTop
    mov  ebx, valueTop
    mov  valueStack[ebx*4], eax     ; scaled index addressing
    ret
PushValue ENDP

PopValue PROC USES ebx
    mov  ebx, valueTop
    mov  eax, valueStack[ebx*4]
    DEC  valueTop
    ret
PopValue ENDP

; ---------------------------------------------------------------------
; PowerRec: recursive power, base^exp, exp >= 0.
; Stack frame with parameters passed on the stack.
; PowerRec(a, 0) = 1, otherwise a * PowerRec(a, exp-1).
; ---------------------------------------------------------------------
PowerRec PROC USES ebx, baseVal:SDWORD, expVal:SDWORD
    cmp  expVal, 0
    JE   powerBase
    mov  eax, expVal
    DEC  eax
    INVOKE PowerRec, baseVal, eax   ; recursive CALL, args on stack
    mov  ebx, eax
    mov  eax, baseVal
    IMUL eax, ebx                   ; MUL family: signed multiply
    ret
powerBase:
    mov  eax, 1
    ret
PowerRec ENDP

; ---------------------------------------------------------------------
; EvaluatePostfix: scan postfixBuffer, e.g. "3 4 + 2 *"
; Numbers/variables are pushed, operators pop two values (or one
; for unary ~), apply the operation, and push the result.
; lastError: 1 = invalid expression, 2 = division by zero.
; ---------------------------------------------------------------------
EvaluatePostfix PROC USES eax ebx ecx edx esi
    LOCAL leftVal:SDWORD, rightVal:SDWORD, numVal:SDWORD
    mov  lastError, 0
    mov  valueTop, -1
    lea  esi, postfixBuffer
    cld

evalLoop:
    LODSB
    cmp  al, 0
    JE   evalDone
    cmp  al, ' '
    JE   evalLoop

    ; ---- number token
    cmp  al, '0'
    JL   evalAlpha
    cmp  al, '9'
    JG   evalAlpha
    mov  numVal, 0
digitLoop:
    movzx ecx, al                   ; digit in ECX (MUL overwrites EDX)
    sub  ecx, '0'
    mov  eax, numVal
    mov  ebx, 10
    MUL  ebx                        ; MUL: numVal = numVal * 10
    add  eax, ecx                   ; ADD digit
    mov  numVal, eax
    LODSB
    cmp  al, '0'
    JL   digitDone
    cmp  al, '9'
    JG   digitDone
    JMP  digitLoop
digitDone:
    DEC  esi
    mov  eax, numVal
    call PushValue
    JMP  evalLoop

evalAlpha:
    mov  ah, al
    AND  ah, 0DFh
    cmp  ah, 'A'
    JL   evalOperator
    cmp  ah, 'Z'
    JG   evalOperator
    movzx ebx, ah
    sub  ebx, 'A'
    mov  eax, variables[ebx*4]      ; scaled index: A..Z values
    call PushValue
    JMP  evalLoop

evalOperator:
    cmp  al, '~'                    ; unary minus: one operand
    JE   doUnary
    ; binary operator: needs two values, e.g. "3+" or "*4" is an error
    cmp  valueTop, 1
    JL   evalError
    ; pop right, then left (hardware PUSH/POP keeps the operator in AL)
    push eax
    call PopValue
    mov  rightVal, eax
    call PopValue
    mov  leftVal, eax
    pop  eax

    cmp  al, '+'
    JE   doAdd
    cmp  al, '-'
    JE   doSub
    cmp  al, '*'
    JE   doMul
    cmp  al, '/'
    JE   doDivide
    cmp  al, '%'
    JE   doDivide
    cmp  al, '^'
    JE   doPower
    JMP  evalError

doAdd:
    mov  eax, leftVal
    ADD  eax, rightVal
    call PushValue
    JMP  evalLoop
doSub:
    mov  eax, leftVal
    SUB  eax, rightVal
    call PushValue
    JMP  evalLoop
doMul:
    mov  eax, leftVal
    IMUL eax, rightVal
    call PushValue
    JMP  evalLoop
doDivide:                           ; shared by / and %
    mov  cl, al                     ; remember which operator
    cmp  rightVal, 0
    JE   divZero
    mov  eax, leftVal
    cmp  rightVal, -1               ; IDIV faults on -2147483648 / -1
    JNE  divSafe
    NEG  eax                        ; x / -1 = -x
    xor  edx, edx                   ; x % -1 = 0
    JMP  divPick
divSafe:
    CDQ                             ; sign-extend EAX into EDX:EAX
    IDIV rightVal                   ; quotient in EAX, remainder in EDX
divPick:
    cmp  cl, '%'
    CMOVE eax, edx                  ; CMOVcc: % keeps the remainder
    call PushValue
    JMP  evalLoop
doPower:
    cmp  rightVal, 0
    JL   evalError                  ; negative exponent not supported
    cmp  rightVal, MAX_POWER
    JG   evalError                  ; keeps PowerRec's recursion safe
    INVOKE PowerRec, leftVal, rightVal
    call PushValue
    JMP  evalLoop
doUnary:
    cmp  valueTop, 0
    JL   evalError                  ; nothing to negate
    call PopValue
    NEG  eax
    call PushValue
    JMP  evalLoop

evalDone:
    cmp  valueTop, 0
    JNE  evalError                  ; exactly one value must remain
    call PopValue
    mov  lastResult, eax
    ret
divZero:
    mov  lastError, 2
    ret
evalError:
    mov  lastError, 1
    ret
EvaluatePostfix ENDP

; ---------------------------------------------------------------------
; AverageHistoryFPU: average of history results using the FPU.
; FLD loads, FADD adds, FDIV divides, FSTP stores the result.
; ---------------------------------------------------------------------
AverageHistoryFPU PROC USES eax ebx ecx edx esi
    cmp  historyCount, 0
    JE   noHistory
    FINIT
    FLDZ                            ; FPU stack: 0.0 (running sum)
    mov  ecx, historyCount
    lea  esi, historyArray
sumLoop:
    mov  eax, (HistoryEntry PTR [esi]).result
    mov  sumValue, eax
    FILD sumValue                   ; load one result
    FADD                            ; FADD: sum = sum + result
    add  esi, SIZEOF HistoryEntry   ; indirect addressing, next struct
    LOOP sumLoop                    ; LOOP instruction
    mov  eax, historyCount
    mov  countValue, eax
    FILD countValue
    FDIV                            ; average = sum / count
    FLD1
    FMUL                            ; FMUL by 1.0 (keeps value, shows FMUL)
    FSTP avgValue                   ; store as REAL4
    mPrintColor msgAvg, COLOR_ACCENT
    ; print average as simple decimal, e.g. 14.00 (not scientific)
    mSetColor COLOR_VALUE
    FLD  avgValue
    mov  countValue, 100
    FILD countValue
    FMUL                            ; average * 100
    FISTP sumValue                  ; scaled integer, e.g. 1400
    mov  eax, sumValue
    CDQ
    mov  ebx, 100
    IDIV ebx                        ; EAX = whole part, EDX = fraction
    push edx
    call WriteInt
    mov  al, '.'
    call WriteChar
    pop  eax
    cmp  eax, 0
    JGE  fracOk
    NEG  eax
fracOk:
    cmp  eax, 10
    JGE  fracPrint
    push eax
    mov  al, '0'
    call WriteChar
    pop  eax
fracPrint:
    call WriteDec
    mSetColor COLOR_NORMAL
    mNewLine
    ret
noHistory:
    mPrintColor msgNoHist, COLOR_INFO
    mNewLine
    ret
AverageHistoryFPU ENDP

; ---------------------------------------------------------------------
; BuildTreeAndTraverse: traverse a binary tree stored in an array.
; Node i has left child 2*i+1 and right child 2*i+2 (SHL for *2).
; BFS uses an explicit queue, DFS uses an explicit stack.
; For 7 nodes BFS prints 0 1 2 3 4 5 6 and DFS prints 0 1 3 4 2 5 6.
; ---------------------------------------------------------------------
BuildTreeAndTraverse PROC USES eax ebx ecx edx esi edi
    LOCAL curNode:SDWORD, stackSize:DWORD, queueHead:DWORD, queueTail:DWORD
    lea  esi, postfixBuffer
    cmp  BYTE PTR [esi], 0
    JE   treeEmpty                  ; no expression evaluated yet
    mov  treeCount, 7

    ; ---- BFS with an explicit queue
    mPrintColor msgBFS, COLOR_ACCENT
    mSetColor COLOR_VALUE
    mov  queueArray[0], 0
    mov  queueHead, 0
    mov  queueTail, 1
bfsLoop:
    mov  ebx, queueHead
    cmp  ebx, queueTail
    JGE  bfsDone
    mov  eax, queueArray[ebx*4]
    mov  curNode, eax
    call WriteDec
    mov  al, ' '
    call WriteChar
    INC  queueHead
    ; enqueue left child 2*i+1
    mov  eax, curNode
    SHL  eax, 1
    INC  eax
    cmp  eax, treeCount
    JGE  bfsRight
    mov  ecx, queueTail
    mov  queueArray[ecx*4], eax
    INC  queueTail
bfsRight:
    mov  eax, curNode
    SHL  eax, 1
    add  eax, 2                     ; right child 2*i+2
    cmp  eax, treeCount
    JGE  bfsLoop
    mov  ecx, queueTail
    mov  queueArray[ecx*4], eax
    INC  queueTail
    JMP  bfsLoop
bfsDone:
    mSetColor COLOR_NORMAL
    mNewLine

    ; ---- DFS (preorder) with an explicit stack
    mPrintColor msgDFS, COLOR_ACCENT
    mSetColor COLOR_VALUE
    mov  nodeStack[0], 0
    mov  stackSize, 1
dfsLoop:
    cmp  stackSize, 0
    JE   dfsDone
    DEC  stackSize
    mov  ecx, stackSize
    mov  eax, nodeStack[ecx*4]
    mov  curNode, eax
    call WriteDec
    mov  al, ' '
    call WriteChar
    ; push right child first, so left child is popped first
    mov  eax, curNode
    SHL  eax, 1
    add  eax, 2
    cmp  eax, treeCount
    JGE  dfsLeft
    mov  ecx, stackSize
    mov  nodeStack[ecx*4], eax
    INC  stackSize
dfsLeft:
    mov  eax, curNode
    SHL  eax, 1
    INC  eax
    cmp  eax, treeCount
    JGE  dfsLoop
    mov  ecx, stackSize
    mov  nodeStack[ecx*4], eax
    INC  stackSize
    JMP  dfsLoop
dfsDone:
    mSetColor COLOR_NORMAL
    mNewLine
    ret
treeEmpty:
    mPrintColor msgNoTree, COLOR_INFO
    mNewLine
    ret
BuildTreeAndTraverse ENDP


; ================= history.asm =================
; =====================================================================
; history.asm - Member 2
; Array of HistoryEntry structures: add, show, bubble-sort by result,
; linear search, and save to file with Win32 CreateFile/WriteFile.
; =====================================================================

.data
fileName    BYTE "history.txt",0
msgHistHead BYTE "History (expression | postfix | result):",0
msgFound    BYTE "Found in history at index: ",0
msgNotFound BYTE "Not found in history.",0
msgBar      BYTE " | ",0
fileHandle  DWORD ?
bytesWritten DWORD ?
bytesRead   DWORD ?
readBuffer  BYTE 256 DUP(0)
lineBuffer  BYTE 13, 10, 158 DUP(0)     ; starts with CR LF (the newline)
maxResult   SDWORD -2147483648

.code
; ---------------------------------------------------------------------
; AddHistory: copy input/postfix/result into historyArray[count]
; String copy with REP MOVSB, base-index addressing into the struct.
; ---------------------------------------------------------------------
AddHistory PROC USES eax ebx ecx edx esi edi
    mov  eax, historyCount
    cmp  eax, HISTORY_MAX
    JGE  addDone                    ; history full: keep first 20
    ; edi = &historyArray[count]
    mov  ebx, SIZEOF HistoryEntry
    MUL  ebx
    lea  edi, historyArray
    add  edi, eax
    mov  ebx, edi                   ; EBX = entry address (kept across calls)

    ; copy infix text (63 chars max) with REP MOVSB
    lea  esi, inputBuffer
    mov  ecx, 63
    cld
    REP  MOVSB                      ; string primitive with REP

    ; copy postfix text into the postfixText field
    lea  esi, postfixBuffer
    lea  edi, (HistoryEntry PTR [ebx]).postfixText
    mov  ecx, 63
    REP  MOVSB

    ; store result and time in the same structure entry
    mov  eax, lastResult
    mov  (HistoryEntry PTR [ebx]).result, eax
    INVOKE GetTickCount
    mov  (HistoryEntry PTR [ebx]).ticks, eax
    mov  eax, lastResult
    mov  ecx, maxResult
    cmp  eax, ecx
    CMOVG ecx, eax                  ; CMOVcc: keep the larger result
    mov  maxResult, ecx
    INC  historyCount
addDone:
    ret
AddHistory ENDP

; ---------------------------------------------------------------------
; ShowHistory: print every entry, one per line
; ---------------------------------------------------------------------
ShowHistory PROC USES eax ebx ecx edx esi
    mPrintColor msgHistHead, COLOR_TITLE
    mNewLine
    mov  ecx, historyCount
    JECXZ showDone                  ; JECXZ: nothing to show
    lea  esi, historyArray
showLoop:
    lea  edx, (HistoryEntry PTR [esi]).exprText
    call WriteString
    mPrintString msgBar
    lea  edx, (HistoryEntry PTR [esi]).postfixText
    call WriteString
    mPrintString msgBar
    mSetColor COLOR_VALUE
    mov  eax, (HistoryEntry PTR [esi]).result
    call WriteInt
    mSetColor COLOR_NORMAL
    mNewLine
    add  esi, SIZEOF HistoryEntry
    LOOP showLoop
showDone:
    ret
ShowHistory ENDP

; ---------------------------------------------------------------------
; SortHistoryByResult: bubble sort, ascending by result.
; The result and ticks fields are swapped with XCHG, and the two text
; fields (128 bytes) through a temporary structure with REP MOVSB.
; ---------------------------------------------------------------------
SortHistoryByResult PROC USES eax ebx ecx edx esi edi
    LOCAL i:DWORD, j:DWORD, tempEntry:HistoryEntry
    cmp  historyCount, 2
    JL   sortDone
    mov  i, 0
outerLoop:
    mov  eax, historyCount
    DEC  eax
    cmp  i, eax
    JGE  sortDone
    mov  j, 0
innerLoop:
    mov  eax, historyCount
    DEC  eax
    sub  eax, i
    cmp  j, eax
    JGE  innerDone
    ; esi = &history[j], edi = &history[j+1]
    mov  eax, j
    mov  ebx, SIZEOF HistoryEntry
    MUL  ebx
    lea  esi, historyArray
    add  esi, eax
    lea  edi, [esi + SIZEOF HistoryEntry]
    mov  eax, (HistoryEntry PTR [esi]).result
    cmp  eax, (HistoryEntry PTR [edi]).result
    JLE  noSwap
    ; swap result and ticks with XCHG
    XCHG eax, (HistoryEntry PTR [edi]).result
    mov  (HistoryEntry PTR [esi]).result, eax
    mov  eax, (HistoryEntry PTR [esi]).ticks
    XCHG eax, (HistoryEntry PTR [edi]).ticks
    mov  (HistoryEntry PTR [esi]).ticks, eax
    ; swap exprText + postfixText (128 bytes) using tempEntry buffer
    mov  ebx, esi                   ; EBX = &history[j]
    mov  edx, edi                   ; EDX = &history[j+1]
    lea  edi, tempEntry
    mov  ecx, 128
    cld
    REP  MOVSB                      ; temp = history[j] texts
    mov  esi, edx
    mov  edi, ebx
    mov  ecx, 128
    REP  MOVSB                      ; history[j] = history[j+1] texts
    lea  esi, tempEntry
    mov  edi, edx
    mov  ecx, 128
    REP  MOVSB                      ; history[j+1] = temp
noSwap:
    INC  j
    JMP  innerLoop
innerDone:
    INC  i
    JMP  outerLoop
sortDone:
    ret
SortHistoryByResult ENDP

; ---------------------------------------------------------------------
; SearchHistory: linear search for a result value (parameter on stack)
; Prints the index, or "not found".
; ---------------------------------------------------------------------
SearchHistory PROC USES eax ebx ecx edx esi, targetResult:SDWORD
    LOCAL foundIdx:SDWORD
    mov  foundIdx, -1
    mov  ecx, historyCount
    JECXZ searchPrint
    lea  esi, historyArray
    xor  ebx, ebx                   ; index = 0
searchLoop:
    mov  eax, (HistoryEntry PTR [esi]).result
    cmp  eax, targetResult
    JNE  searchNext
    mov  foundIdx, ebx
    JMP  searchPrint
searchNext:
    add  esi, SIZEOF HistoryEntry
    INC  ebx
    LOOP searchLoop
searchPrint:
    cmp  foundIdx, 0
    JL   notFound
    mPrintColor msgFound, COLOR_OK
    mSetColor COLOR_VALUE
    mov  eax, foundIdx
    call WriteDec
    mSetColor COLOR_NORMAL
    mNewLine
    ret
notFound:
    mPrintColor msgNotFound, COLOR_ERROR
    mNewLine
    ret
SearchHistory ENDP

; ---------------------------------------------------------------------
; SaveHistoryToFile: Win32 CreateFile + WriteFile, then CloseHandle.
; Writes each entry's expression text and a newline to history.txt.
; Also demonstrates ReadFile by reading the file back into a buffer.
; ---------------------------------------------------------------------
SaveHistoryToFile PROC USES eax ebx ecx edx esi
    LOCAL textLen:DWORD
    INVOKE CreateFileA, ADDR fileName, GENERIC_WRITE, 0, 0, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0
    mov  fileHandle, eax
    cmp  eax, -1                    ; INVALID_HANDLE_VALUE
    JE   saveDone

    mov  ecx, historyCount
    JECXZ closeHistFile
    lea  esi, historyArray
writeLoop:
    push ecx                        ; WriteFile changes ECX
    call StrLengthSCASB             ; length of exprText (first field at ESI)
    mov  textLen, eax
    INVOKE WriteFile, fileHandle, esi, textLen, ADDR bytesWritten, 0
    INVOKE WriteFile, fileHandle, ADDR lineBuffer, 2, ADDR bytesWritten, 0
    pop  ecx
    add  esi, SIZEOF HistoryEntry
    LOOP writeLoop

closeHistFile:
    INVOKE CloseHandle, fileHandle
    ; read back check (ReadFile): open again and read 255 bytes
    INVOKE CreateFileA, ADDR fileName, GENERIC_READ, 0, 0, 3, FILE_ATTRIBUTE_NORMAL, 0   ; 3 = OPEN_EXISTING
    cmp  eax, -1
    JE   saveDone
    mov  fileHandle, eax
    INVOKE ReadFile, fileHandle, ADDR readBuffer, 255, ADDR bytesRead, 0
    INVOKE CloseHandle, fileHandle
saveDone:
    ret
SaveHistoryToFile ENDP


; ================= utils.asm =================
; =====================================================================
; utils.asm - shared by both members
; Menu printing (2-D string array), string primitives, checksum with
; shifts/rotates, own LCG random generator, character tests.
; =====================================================================

.data
menuTitle BYTE "--- Menu ---",0
lcgState  DWORD 123456789           ; LCG seed
cmpText1  BYTE "exit",0
cmpText2  BYTE "exit",0
inputRecord INPUT_RECORD <>         ; Win32 INPUT_RECORD buffer
eventsRead  DWORD 0
msgPressKey BYTE "Press any key to continue...",0

.code
; ---------------------------------------------------------------------
; PrintMenu: print the 2-D menu string array, line by line.
; Base-index addressing: menuStrings + line * MENU_WIDTH
; ---------------------------------------------------------------------
PrintMenu PROC USES eax ebx ecx edx
    mNewLine
    mPrintColor menuTitle, COLOR_TITLE
    mNewLine
    mSetColor COLOR_MENU
    xor  ebx, ebx                   ; line index = 0
menuLoop:
    cmp  ebx, MENU_LINES
    JGE  menuDone
    mov  eax, ebx
    mov  ecx, MENU_WIDTH
    MUL  ecx                        ; eax = line * MENU_WIDTH
    lea  edx, menuStrings
    add  edx, eax                   ; base + index offset
    call WriteString
    mNewLine
    INC  ebx
    JMP  menuLoop
menuDone:
    mSetColor COLOR_NORMAL
    ret
PrintMenu ENDP

; ---------------------------------------------------------------------
; ClearBuffer: fill a buffer with zeros using REP STOSB
; Parameters on stack: bufPtr, bufSize (INVOKE / ADDR at call site)
; ---------------------------------------------------------------------
ClearBuffer PROC USES eax ecx edi, bufPtr:PTR BYTE, bufSize:DWORD
    mov  edi, bufPtr
    mov  ecx, bufSize
    xor  eax, eax                   ; AL = 0
    cld
    REP  STOSB                      ; string primitive with REP
    ret
ClearBuffer ENDP

; ---------------------------------------------------------------------
; CopyString: copy strLen bytes with REP MOVSB
; ---------------------------------------------------------------------
CopyString PROC USES ecx esi edi, srcPtr:PTR BYTE, dstPtr:PTR BYTE, strLen:DWORD
    mov  esi, srcPtr
    mov  edi, dstPtr
    mov  ecx, strLen
    cld
    REP  MOVSB
    ret
CopyString ENDP

; ---------------------------------------------------------------------
; ChecksumString: simple checksum using ROL, ROR, RCL, RCR, SHL, SHR,
; AND, OR, XOR and TEST. Returns checksum in EAX.
; ---------------------------------------------------------------------
ChecksumString PROC USES ebx ecx edx esi, strPtr:PTR BYTE
    LOCAL checksum:DWORD
    mov  checksum, 0
    mov  esi, strPtr
    cld
checksumLoop:
    LODSB                           ; next character
    cmp  al, 0
    JE   checksumDone
    movzx ebx, al
    mov  eax, checksum
    ROL  eax, 5                     ; rotate left
    XOR  eax, ebx                   ; mix in character
    AND  eax, 0FFFFFFFh             ; mask with AND
    OR   eax, 1                     ; set low bit with OR
    mov  checksum, eax
    JMP  checksumLoop
checksumDone:
    mov  eax, checksum
    ROR  eax, 3                     ; rotate right
    SHL  eax, 1                     ; shift left
    SHR  eax, 1                     ; shift right (back)
    clc
    RCL  eax, 1                     ; rotate through carry left
    RCR  eax, 1                     ; rotate through carry right
    TEST eax, eax                   ; set flags for caller
    ret
ChecksumString ENDP

; ---------------------------------------------------------------------
; NextRandomLCG: own random generator (linear congruential).
; state = state * 1103515245 + 12345, return high bits (SHR).
; Used beside Irvine Randomize / RandomRange in main.asm.
; ---------------------------------------------------------------------
NextRandomLCG PROC USES ebx edx
    mov  eax, lcgState
    mov  ebx, 1103515245
    MUL  ebx
    ADD  eax, 12345
    mov  lcgState, eax
    SHR  eax, 16
    AND  eax, 7FFFh
    ret
NextRandomLCG ENDP

; ---------------------------------------------------------------------
; IsDigitChar / IsAlphaChar: return 1 in EAX if true, else 0.
; Uses CMP + SETcc.
; ---------------------------------------------------------------------
IsDigitChar PROC, chVal:BYTE
    cmp  chVal, '0'
    SETAE al
    cmp  chVal, '9'
    SETBE ah
    AND  al, ah
    movzx eax, al
    ret
IsDigitChar ENDP

IsAlphaChar PROC USES ebx, chVal:BYTE
    mov  bl, chVal
    AND  bl, 0DFh                   ; upper case
    cmp  bl, 'A'
    SETAE al
    cmp  bl, 'Z'
    SETBE ah
    AND  al, ah
    movzx eax, al
    ; string compare demo with REPE CMPSB:
    push esi
    push edi
    push ecx
    lea  esi, cmpText1
    lea  edi, cmpText2
    mov  ecx, 4
    cld
    REPE CMPSB                      ; compare "exit" with "exit"
    pop  ecx
    pop  edi
    pop  esi
    ret
IsAlphaChar ENDP


; ---------------------------------------------------------------------
; StrLengthSCASB: string length using REPNE SCASB (search for 0)
; Input: ESI = string address. Output: EAX = length.
; ---------------------------------------------------------------------
StrLengthSCASB PROC USES ecx edi
    mov  edi, esi
    xor  eax, eax                   ; search for null byte
    mov  ecx, -1
    cld
    REPNE SCASB                     ; scan until AL found
    not  ecx
    DEC  ecx
    mov  eax, ecx
    ret
StrLengthSCASB ENDP

; ---------------------------------------------------------------------
; WaitKey: wait for a key using Win32 ReadConsoleInput, after first
; checking Irvine ReadKey (non-blocking) and flushing it if present.
; Only a key PRESS ends the wait (the Enter release left over from
; the menu input is skipped).
; ---------------------------------------------------------------------
WaitKey PROC USES eax ebx ecx edx
    mPrintColor msgPressKey, COLOR_INFO
    call ReadKey                    ; Irvine32 non-blocking key check
    INVOKE GetStdHandle, STD_INPUT_HANDLE
    mov  ebx, eax
waitLoop:
    INVOKE ReadConsoleInputA, ebx, ADDR inputRecord, 1, ADDR eventsRead
    cmp  WORD PTR inputRecord, 1    ; EventType 1 = keyboard event
    JNE  waitLoop
    cmp  DWORD PTR inputRecord+4, 0 ; key-down flag: 0 = key released
    JE   waitLoop
    mNewLine
    ret
WaitKey ENDP


END main
