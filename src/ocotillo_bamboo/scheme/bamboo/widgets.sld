;;> Compose keyed widgets directly inside ordinary layout containers.
(define-library (bamboo widgets)
  (export number-field minimum maximum step scrub precision integer-mode suffix select-all-on-focus parse-number format-number rounding on-delta
          widget-theme toolbar tab tab-bar segmented property-inspector property-row section xyz-field linked
          button toggle checkbox slider radio-group dropdown scroll-list progress-bar
          text-field text-area placeholder max-length validate-text bind-value value-binding
          widget-bindings widget-contexts widget-view mount-widgets!)
  (import (scheme base) (bamboo layout) (bamboo ui)
          (prefix (bamboo controls) c:)
          (only (srfi 1) list-index filter delete-duplicates every)
          (only (bamboo controls) minimum maximum step scrub precision integer-mode suffix select-all-on-focus parse-number format-number rounding on-delta
                placeholder max-length validate-text bind-value value-binding)
          (bamboo control-input) (bamboo control-style))
  (begin
    (define-record-type <widget>
      (widget item render) widget?
      (item item-of) (render renderer))
    (define widget-theme (make-parameter night-theme))
    (define (default-view)
      (let ((theme (widget-theme)))
        (lambda (group item) (control-view group item theme))))
    (define (slot-widget node)
      (let ((value (and (flow-object? node) (eq? (flow-kind node) 'slot)
                        (property node 'value))))
        (unless (widget? value) (error "expected a widget"))
        value))
    ;;> Supply a custom presentation receiving the focus group and item.
    ;;> Key the interactive region with the item's ID.
    (define (widget-view node render)
      (unless (procedure? render) (error "expected widget renderer"))
      (flow-slot (widget (item-of (slot-widget node)) render)))
    (define-syntax widgets
      (syntax-rules ()
        ((_ (name constructor) ...)
         (begin (define (name . args) (flow-slot (widget (apply constructor args) (default-view)))) ...))))
    (widgets (number-field c:number-field) (button c:button) (toggle c:toggle) (checkbox c:checkbox)
             (slider c:slider) (radio-group c:radio-group) (dropdown c:dropdown)
             (scroll-list c:scroll-list) (progress-bar c:progress-bar)
             (text-field c:text-field) (text-area c:text-area))

    (include "components.scm")
    (define widget-bindings (append c:control-bindings pointer-bindings))
    (define widget-contexts (list c:control-context pointer-context))

    ;;> Build receives logical width and height. Supply a back action and
    ;;> optionally an output-pixel pointer reader. Close with close-ui!.
    (define (mount-widgets! app inputs build back . reader)
      (define view #f)
      (define group (c:make-controls '() (lambda () (when view (invalidate-ui! view)))))
      (define (present w h)
        (let ((tree (build w h)) (items '()))
          ;; Walk the finished tree, since constructor evaluation order
          ;; need not match visual focus order.
          (define (collect node)
            (if (eq? (flow-kind node) 'slot)
                (set! items (cons (item-of (slot-widget node)) items))
                (for-each collect (flow-children node))))
          (collect tree)
          (c:reconcile-controls! group (reverse items))
          (map-flow-slots tree
            (lambda (entry) ((renderer entry) group (item-of entry))))))
      (unless (and (procedure? build) (procedure? back)
                   (or (null? reader) (and (null? (cdr reader)) (procedure? (car reader)))))
        (error "expected widget builder, back action and optional pointer reader"))
      (set! view (mount-ui! app present))
      (guard (e (else (close-ui! view) (raise e)))
        (let ((channel (apply attach-controls! app view group inputs back reader)))
          (on-ui-layout! view
            (lambda (event) (when (eq? event 'close) (detach-controls! channel)))))
        view))))
