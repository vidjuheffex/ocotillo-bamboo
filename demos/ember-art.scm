;; Pixel art for Embertrail. Ridgepack's sprite and upload helpers turn
;; these indexed drawings into transparent, nearest-sampled textures.
;; setup! builds all three sets of artwork once, after Panda opens.

;; Each string draws the left 16 pixels of one row. A hexadecimal digit
;; selects a color, including 0 for the dark outline and a for white.
;; A dot fails the numeric conversion and leaves the pixel transparent.
(define (fox)
  (define image (PNMImage 32 32 4))
  (define colors (map swatch '("171828" "743942" "bb5130" "f28438" "ffc262"
                               "fff3ce" "e8aa76" "205165" "2a937b" "71d890" "fffef1")))
  ;; Mirror the ears and muzzle. The scarf knot and its flying tail are
  ;; drawn on just one side, over the collar.
  (define (dot x y i) (pixel! image x y (list-ref colors i)))
  (define (stroke y x end i)
    (do ((k x (+ k 1))) ((> k end)) (dot k y i)))
  (for-each
    (lambda (row y)
      (do ((x 0 (+ x 1))) ((= x 16))
        (let ((v (string->number (substring row x (+ x 1)) 16)))
          (when v (dot x y v) (dot (- 31 x) y v)))))
    '("...00..........."
      "...030.........."
      "...0430........."
      "...04330........"
      "...043230......."
      "...0411230...000"
      "...0416123000433"
      "...0315613433333"
      "...0315633333433"
      "....021333334433"
      "....023333333443"
      "...0233344433333"
      "...0233333333333"
      "..00233300033333"
      "...023330a033333"
      "...0236300033355"
      "..05555500033555"
      ".065555555555500"
      "...0655555555500"
      "....066555555551"
      "......0665555555"
      "......0786666555"
      ".....07889988888"
      ".....07788899999"
      "....077778888888"
      "...0177777777774"
      "...0133777711145"
      "..01233377111114"
      "..01233377111111"
      "..01123377111111") (iota 30 2))
  ;; The 30 mirrored rows start at y = 2. Paint over the right shoulder
  ;; with horizontal strokes, first the scarf outline and then the folds.
  (stroke 24 21 28 0) (stroke 23 24 30 0) (stroke 22 26 31 0)
  (stroke 24 22 26 8) (stroke 23 25 29 9) (stroke 25 21 24 7)
  (upload image))

;; The sprite helper in ridge-art.scm supplies color 0 and centers each
;; drawing on a 16 by 16 canvas. The two mantles share a silhouette.
;; Change their palettes below to recolor them independently.
(define (relic-art)
  (define steel '("58476a" "8997ba" "dbf2f6" "ffffff" "a25b32" "ffbe59" "69412c"))
  (define wood '("7c3d31" "cc6934" "ffad46" "ffe39a" "d2dbb2" "8c5735" "4f3745"))
  (define (mantle palette)
    (sprite palette
      '("......0000......" "....00333300...." "...0322442230..." "...0321000120..."
        "..032100000120.." "..032100000120.." "...0221000120..." "..033326621220.."
        ".0322326622120.." ".03223155122120." ".03213155122120." "0322131551122120"
        "0321131555112120" ".00113355511200." "...000000000....")))
  ;; The catalog's art indices run from sword (0) to sun shard (5).
  (list
    (sprite steel
      '(".............00." "............030." "...........0430." "..........04320."
        ".........04320.." "........04320..." "..00...04320...." "..060.04320....."
        "...0604320......" "....06620......." "....05660......." "...0750060......"
        "..0750..00......" ".0660..........." ".060............"))
    (sprite wood
      '("....000000......" "....05243300...." ".....05122330..." ".....05.001260.."
        ".....05....0260." "......05....020." "......05....060." "......050000060."
        "......050000060." "......05....060." "......05....020." ".....05....0260."
        ".....05.001260.." ".....05122330..." "....05243300...." "....000000......"))
    (mantle '("6f3043" "ba4144" "ff8056" "eb6546" "543147" "ffda71"))
    (mantle '("343868" "405685" "80c9ec" "5783b9" "202a49" "e6f8fd"))
    (sprite '("30535c" "288071" "48d395" "b3ffd2" "9e6335" "fad678")
      '("....00....00...." "....060..060...." ".....060060....." "......0660......"
        ".....006600....." "....06344360...." "...0634322360..." "..063432222160.."
        "..063432222160.." "...0633222160..." "....06322160...." ".....062160....."
        "......0660......" ".......00......."))
    (sprite wood
      '(".......00......." "......0440......" "..00..0330..00.." "..030032230030.."
        "...0323443230..." "...0234444320..." "..023444443320.." "0433444433333340"
        "0433433333223340" "..023333332220.." "...0233333220..." "...0323223230..."
        "..030032230030.." "..00..0330..00.." "......0330......" ".......00......."))))

;; A moon over layered ridges behind the scout. The right half stays in
;; shadow to give the inherited cream lettering a quiet backdrop.
(define (camp)
  (define image (PNMImage 128 64 4))
  (define colors (map swatch '("182539" "243351" "3c4263" "654e72" "a05d71"
                               "ed9063" "ffd58a" "fff5c6" "714864" "382f51" "142336")))
  (define (wave x span) (abs (- (modulo x (* 2 span)) span)))
  ;; Compute the skyline once per column. Adding a short triangular wave
  ;; to a broad one breaks up the ridge. Each group of nine columns shares
  ;; a treetop height, so the branches below form a single pine.
  (do ((x 0 (+ x 1))) ((= x 128))
    (let* ((ridge (+ 26 (quotient (* 2 (wave (+ x 8) 19)) 3) (wave x 3)))
           (hill (+ 35 (quotient (wave (+ x 4) 26) 2)))
           (tree (+ 33 (modulo (* (quotient x 9) 7) 19))))
      (do ((y 0 (+ y 1))) ((= y 64))
        ;; The first matching layer supplies the palette index. Test the
        ;; foreground trees first, then hills, ridge, moon, stars and sky.
        ;; t is the distance down from the treetop, in texture pixels.
        (let* ((t (- y tree))
               (lit (and (< x 65) (< y 24)))
               (i (cond
                    ((and (> t 0) (< (abs (- (modulo x 9) 4))
                                     (+ 1 (quotient t 7) (quotient (modulo t 6) 2)))) 10)
                    ((>= y hill) 9) ((>= y ridge) 8)
                    ((and lit (< (+ (square (- x 24)) (square (- y 16))) 72)) 7)
                    ((= (modulo (+ (* x 41) (* y 67)) 239) 0) 6)
                    (else (min 5 (quotient y 6)))))
               ;; Keep the left side bright. Starting at x = 48, blend
               ;; toward the darkest sky color behind Pip's name.
               (shade (if (< x 48) 1.0 (max .08 (- 1.0 (/ (- x 48) 26.))))))
          (pixel! image x y (map (lambda (c d) (+ (* shade c) (* (- 1 shade) d)))
                                  (list-ref colors i) (car colors)))))))
  (upload image))
