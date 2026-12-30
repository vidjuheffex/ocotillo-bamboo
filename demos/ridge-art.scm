;; Original pixel art for Ridgepack. Build the six sprites and skyline once.

;; ridgepack.scm includes this file and calls gear-art and skyline during setup.
;; Each six-digit RGB color becomes three values in Panda's 0 to 1 range.
(define (swatch hex)
  (map (lambda (i) (/ (string->number (substring hex i (+ i 2)) 16) 255.))
       '(0 2 4)))
(define (pixel! image x y rgb)
  (apply call-method image 'set-xel-a x y (append rgb '(1.))))

;; Nearest-neighbor sampling keeps the pixels crisp as the same texture
;; moves between a large locker tile and a small pack slot.
(define (upload image)
  (let ((t (Texture "Ridgepack")))
    (call-method t 'load image)
    (call-method t 'set-magfilter (attribute-ref SamplerState 'FT-nearest))
    (call-method t 'set-minfilter (attribute-ref SamplerState 'FT-nearest))
    t))

;; Read the drawing one row at a time into a transparent 16 by 16 image.
;; A dot leaves a pixel clear. Zero is the shared dark outline, and digits
;; 1 through 7 select colors from this sprite's palette. Short drawings
;; are centered vertically by the starting row passed to iota.
(define (sprite colors rows)
  (let ((bitmap (PNMImage 16 16 4))
        (palette (map swatch (cons "10192b" colors))))
    (for-each
      (lambda (row y)
        (do ((x 0 (+ x 1))) ((= x (string-length row)))
          (let ((v (string->number (substring row x (+ x 1)) 16)))
            (when v (pixel! bitmap x y (list-ref palette v))))))
      rows (iota (length rows) (quotient (- 16 (length rows)) 2)))
    (upload bitmap)))

;; Keep these drawings in locker index order. To recolor an item, change
;; its palette and leave the drawing intact.
(define (gear-art)
  (list
    ;; 1. Thermos
    (sprite '("416485" "91c9db" "d9f7ed" "f8b467" "c36147" "307b89" "63cbc3")
      '(".....000000....."
        "....04343210...."
        "....05555510...."
        ".....033210....."
        "....02332210...."
        "...0232222210..."
        "...0322222210..."
        "...0377777760..."
        "...0777337760..."
        "...0773333760..."
        "...0772332760..."
        "...0677777660..."
        "...0222222210..."
        "...0122222110..."
        "....00000000...."))
    ;; 2. Bedroll
    (sprite '("923f40" "d05a3e" "fa8c4a" "ffd990" "715061" "413758" "f8b76f")
      '(".....000000....."
        "...0034444300..."
        "..034300003320.."
        "..063055550360.."
        "..066066660660.."
        "..033000000320.."
        "..067333333660.."
        "..063222222610.."
        "..067333333660.."
        "..063222222610.."
        "..067333333660.."
        "..063222222610.."
        "..067333333660.."
        "...0122222110..."
        "....00000000...."))
    ;; 3. Trail mix
    (sprite '("785254" "ac6643" "eea14e" "ffdd86" "6faf80" "407164" "fcf2d4")
      '("..000000000000.."
        "..075757575760.."
        "..056666666660.."
        "...0433333320..."
        "...0344233320..."
        "...0333044320..."
        "...0430470320..."
        "...0304744030..."
        "...0330000330..."
        "...0323323320..."
        "...0222222210..."
        "..057555555560.."
        "..065656565660.."
        "..000000000000.."))
    ;; 4. Kettle
    (sprite '("364569" "6889a2" "abbfca" "fff0ce" "ce754c" "f4ac59")
      '("......00000....."
        ".....0665550...."
        "....010000010..."
        "....10.000.11..."
        "000010.050.110.."
        "04310033333010.."
        ".0323444433320.."
        ".0232222222220.."
        "..0344333322210."
        "..0343333322210."
        "..0333333222210."
        "..0122222222110."
        "...00000000000.."))
    ;; 5. Bean stew
    (sprite '("8c393e" "c14938" "f47243" "f8b757" "fff1ba" "a8c5c5" "548399")
      '("....00000000...."
        "...0655555660..."
        "..065666666670.."
        "..076777777770.."
        "..043333333310.."
        "..042222222210.."
        "..042255552210.."
        "..042554455210.."
        "..042555555210.."
        "..042255552210.."
        "..042222222210.."
        "..033333333310.."
        "..076666666670.."
        "...0000000000..."))
    ;; 6. Bilberries
    (sprite '("423568" "6259ab" "9694e2" "d6c2f4" "31716a" "68be7e" "b2d477")
      '("....0000..0000.."
        "....0766006760.."
        ".....05605650..."
        "..00000555000..."
        ".0322300503230.."
        ".0422203304220.."
        ".0222104232210.."
        "..01102121010..."
        "...03230103230.."
        "...04221204220.."
        "....110321110..."
        ".......2210....."
        "........00......"))))

;; Paint the banner into a power-of-two texture for TinyDisplay. The loops
;; visit texture pixels (u, v). The drawing uses a wider 320 by 48 coordinate
;; system (x, y) with the sun centered at (222, 22).
(define (skyline)
  (let* ((image (PNMImage 256 64 4))
         (sky (map swatch '("213048" "303c59" "484969" "705574" "ab6876" "ec936f" "ffb476")))
         (sun (swatch "ffe1a0")) (snow (swatch "ffd1a0"))
         (far (swatch "875777")) (face (swatch "4c455f"))
         (ridge (swatch "2e3854")) (shade (swatch "1a2c42")) (pine (swatch "111f31")))
    ;; Combine triangular waves of different widths to break up the ridges.
    (define (wave x period)
      (abs (- (modulo x (* period 2)) period)))
    (do ((u 0 (+ u 1))) ((= u 256))
      ;; For this column, a through d give the top edges of the distant hills,
      ;; snowy peaks, shadowed ridge and forest floor. Larger y is farther down.
      (let* ((x (quotient (* u 5) 4)) (dx (- x 222))
             (a (+ 19 (quotient (+ (wave x 21) (wave x 8)) 2)))
             (b (+ 10 (quotient (* (wave (+ x 12) 40) 2) 3) (quotient (wave x 5) 2)))
             (c (+ 28 (quotient (wave x 37) 3) (quotient (wave x 9) 2)))
             (d (+ 39 (quotient (wave x 47) 6)))
             (base (quotient x 7))
             (tree-height (+ 4 (modulo (* base base 3) 13)))
             (branch (wave (+ x 4) 4)))
        (do ((v 0 (+ v 1))) ((= v 64))
          (let* ((y (quotient (* v 3) 4)) (dy (- y 22)) (t (- y (- d tree-height)))
                 (ink
                  ;; The first matching layer wins. Work from the pine silhouettes back
                  ;; to the sky, leaving the left side dark for the crossing title.
                  (cond
                    ((or (>= y d)
                         (and (> x 105) (>= t 0)
                              (<= branch (min 3 (+ (quotient t 5) (quotient (modulo t 5) 3)))))) pine)
                    ((or (<= x 109) (>= y c) (< x (+ 98 (quotient (* y 4) 3) (wave y 3)))) shade)
                    ((>= y b)
                     (cond ((< y (+ 16 (modulo x 4))) snow)
                           ((< (modulo (+ x 12) 80) 40) face) (else ridge)))
                    ((>= y a) far)
                    ((<= (+ (* dx dx) (* dy dy)) 100) sun)
                    ((and (< y 16) (= 1 (modulo (+ (* x 11) (* 31 y)) 199))) snow)
                    (else (list-ref sky (min 6 (quotient y 5)))))))
            (pixel! image u v ink)))))
    (upload image)))
