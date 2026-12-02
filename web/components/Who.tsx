import { WHO } from "@/lib/site";
import { IdTile, LanguagePair } from "./Glaze";
import s from "./Who.module.css";

// Who it's for, by relationship rather than by use: the people Shinar is
// built around are ones you already know (marketing brief, section 3). Each
// pair beside its languages; then how you find each other.
export function Who() {
  return (
    <section className={s.who} aria-labelledby="who-title">
      <div className="container">
        <h2 id="who-title" className={`title-2 ${s.title}`}>
          {WHO.title}
        </h2>
        <ul className={s.rows}>
          {WHO.examples.map((example) => (
            <li key={example.title} className={s.row}>
              <span className={s.pair}>
                <LanguagePair language={example.language} />
              </span>
              <div className={s.text}>
                <h3 className={s.rowTitle}>{example.title}</h3>
                <p className={s.rowText}>{example.text}</p>
              </div>
            </li>
          ))}
        </ul>
        <div className={s.find}>
          <IdTile id={WHO.id} />
          <p className={s.line}>{WHO.line}</p>
        </div>
      </div>
    </section>
  );
}
