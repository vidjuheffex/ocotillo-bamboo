(define-library (bamboo mesh)
  (export make-geometry mesh-normals mesh-colors mesh-uvs attach-geometry!)
  (import (scheme base) (ocotillo python) (bamboo profile)
          (only (scheme vector f32) f32vector? f32vector-length)
          (only (scheme vector u32) u32vector? u32vector-length)
          (only builtins isinstance memoryview slice len)
          (only operator setitem)
          (only panda3d.core Geom GeomNode GeomTriangles GeomVertexArrayFormat
                GeomVertexData GeomVertexFormat))
  (begin
    (define-record-type <channel>
      (channel slot data) channel?
      (slot channel-slot)
      (data channel-data))
    (define (mesh-normals data) (channel 1 data))
    (define (mesh-colors data) (channel 2 data))
    (define (mesh-uvs data) (channel 3 data))

    ;; Keep each channel contiguous. The three optional slots yield at
    ;; most eight registered formats, independent of caller option order.
    (define widths '#(3 3 4 2))
    (define names '#("vertex" "normal" "color" "texcoord"))
    (define contents
      (vector (attribute-ref Geom 'C-point) (attribute-ref Geom 'C-normal)
              (attribute-ref Geom 'C-color) (attribute-ref Geom 'C-texcoord)))
    (define formats (make-vector 8 #f))
    (define usage (attribute-ref Geom 'UH-static))

    ;; Resolve these descriptors once. A four-channel mesh casts ten
    ;; views and looks up five writable arrays on every installation.
    (define cast-view (attribute-ref memoryview 'cast))
    (define modify-array (attribute-ref GeomVertexData 'modify-array))
    (define size-vertices! (attribute-ref GeomVertexData 'unclean-set-num-rows))
    (define index-type! (attribute-ref GeomTriangles 'set-index-type))
    (define index-array (attribute-ref GeomTriangles 'modify-vertices))
    (define close-faces! (attribute-ref GeomTriangles 'close-primitive))
    (define highest-index (attribute-ref GeomTriangles 'get-max-vertex))
    (define add-faces! (attribute-ref Geom 'add-primitive))

    (define build-timer (make-timer "App:Bamboo:Mesh:Build"))
    (define indices-timer (make-timer "App:Bamboo:Mesh:Build:Indices"))
    (define channels-timer (make-timer "App:Bamboo:Mesh:Build:Channels"))
    (define attach-timer (make-timer "App:Bamboo:Mesh:Attach"))

    (define (vertex-format channels)
      (let ((key (+ (if (vector-ref channels 1) 1 0)
                    (if (vector-ref channels 2) 2 0)
                    (if (vector-ref channels 3) 4 0))))
        (or (vector-ref formats key)
            (let ((layout (GeomVertexFormat)))
              (do ((i 0 (+ i 1))) ((= i 4))
                (when (vector-ref channels i)
                  (call-method layout 'add-array
                    (GeomVertexArrayFormat (vector-ref names i) (vector-ref widths i)
                                           (attribute-ref Geom 'NT-float32)
                                           (vector-ref contents i)))))
              (let ((registered (call-method GeomVertexFormat 'register-format layout)))
                (vector-set! formats key registered)
                registered)))))

    (define (collect-channels positions rows options)
      (let ((channels (vector positions #f #f #f)))
        (for-each
          (lambda (option)
            (unless (channel? option) (error "unknown mesh option" option))
            (let ((i (channel-slot option)) (data (channel-data option)))
              (when (vector-ref channels i)
                (error "duplicate mesh channel" (vector-ref names i)))
              (unless (and (f32vector? data)
                           (= (f32vector-length data) (* rows (vector-ref widths i))))
                (error "expected one float32 attribute per vertex" (vector-ref names i)))
              (vector-set! channels i data)))
          options)
        channels))

    ;; Size the array first. The temporary typed view expires at the
    ;; end of the assignment, before Panda can resize the buffer.
    (define (copy-array! destination source format)
      (setitem (cast-view (cast-view (memoryview destination) "B") format)
               (slice (len source)) source))

    (define (make-triangles indices rows)
      (unless (and (u32vector? indices) (positive? (u32vector-length indices))
                   (zero? (remainder (u32vector-length indices) 3)))
        (error "expected nonempty uint32 index triples"))
      (let ((triangles (GeomTriangles usage)))
        (index-type! triangles (attribute-ref Geom 'NT-uint32))
        (let ((array (index-array triangles)))
          (call-method array 'unclean-set-num-rows (u32vector-length indices))
          (copy-array! array indices "I"))
        (close-faces! triangles)
        ;; Panda scans the copied buffer in native code. Its signed result
        ;; can be negative for a large unsigned index.
        (let ((highest (highest-index triangles)))
          (unless (< -1 highest rows) (error "triangle index outside vertex array" highest)))
        triangles))

    (define (make-geometry positions indices . options)
      (with-timer build-timer
        (unless (and (f32vector? positions) (positive? (f32vector-length positions))
                     (zero? (remainder (f32vector-length positions) 3)))
          (error "expected nonempty float32 position triples"))
        (let* ((rows (quotient (f32vector-length positions) 3))
               (channels (collect-channels positions rows options))
               (triangles (with-timer indices-timer (make-triangles indices rows)))
               (data (GeomVertexData "bamboo" (vertex-format channels) usage)))
          (size-vertices! data rows)
          (with-timer channels-timer
            (let loop ((slot 0) (array 0))
              (when (< slot 4)
                (let ((source (vector-ref channels slot)))
                  (if source
                      (begin
                        (copy-array! (modify-array data array) source "f")
                        (loop (+ slot 1) (+ array 1)))
                      (loop (+ slot 1) array))))))
          (let ((geometry (Geom data)))
            (add-faces! geometry triangles)
            geometry))))

    (define (attach-geometry! parent name geometry)
      (with-timer attach-timer
        (when (call-method parent 'is-empty) (error "empty parent" name))
        (unless (isinstance geometry Geom) (error "expected Panda3D Geom" geometry))
        (let ((node (GeomNode (str name))))
          (call-method node 'add-geom geometry)
          (call-method parent 'attach-new-node node))))))
