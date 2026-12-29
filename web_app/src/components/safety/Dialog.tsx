import React from 'react';

/** A modal that closes with Escape or its buttons, unless it is busy. */
export default function Dialog({ title, busy = false, onClose, children }: {
  title: string; busy?: boolean; onClose: () => void; children: React.ReactNode;
}) {
  const ref = React.useRef<HTMLDialogElement>(null);
  const titleId = React.useId();
  React.useEffect(() => {
    const dialog = ref.current;
    dialog?.showModal();
    return () => dialog?.close();
  }, []);
  return (
    <dialog ref={ref} className="modal-content" aria-labelledby={titleId} style={{ maxWidth: 480, margin: 'auto', color: 'inherit' }}
      onCancel={(event) => { event.preventDefault(); if (!busy) onClose(); }}>
      <div className="modal-header"><h2 id={titleId} style={{ fontSize: '1.2rem' }}>{title}</h2></div>
      <div className="modal-body">{children}</div>
    </dialog>
  );
}
