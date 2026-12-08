// The heading half of a collapsible panel; useSectionOpen holds whether it
// is open.
export function SectionToggle({ title, open, onToggle }) {
  return (
    <h2 className="section-heading">
      <button type="button" className="section-toggle" onClick={onToggle} aria-expanded={open}>
        <span>{title}</span>
        <span className="plant-chevron" aria-hidden="true">{open ? '−' : '+'}</span>
      </button>
    </h2>
  )
}
