// The public index of short product updates.
import { pageMetadata } from "../site";
import { displayDate, postPath, posts } from "./posts";

export const metadata = pageMetadata("/blog/", "Reecho Blog — Product updates", "Release notes and short updates from the makers of Reecho, the Mac dictation app.");

export default function Blog() {
  return <main className="wrap journal">
    <a className="text-link" href="/">← Reecho</a>
    <h1>Blog</h1>
    <ol className="post-list">
      {posts.map(post => <li key={post.slug}>
        <time dateTime={post.date}>{displayDate(post.date)}</time>
        <div><h2><a href={postPath(post)}>{post.title}</a></h2><p>{post.summary}</p></div>
      </li>)}
    </ol>
  </main>;
}
