// Each published update gets a static permalink and its own share metadata.
import Image from "next/image";
import { notFound } from "next/navigation";
import { pageMetadata, repository } from "../../site";
import { displayDate, postPath, posts } from "../posts";

type Props = { params: Promise<{ slug: string }> };
export const dynamicParams = false;
export const generateStaticParams = () => posts.map(({ slug }) => ({ slug }));

async function getPost({ params }: Props) {
  const { slug } = await params;
  return posts.find(post => post.slug === slug) ?? notFound();
}

export async function generateMetadata(props: Props) {
  const post = await getPost(props);
  const metadata = pageMetadata(postPath(post), post.title + " · Reecho", post.summary);
  return { ...metadata, openGraph: { ...metadata.openGraph, type: "article", publishedTime: post.date } };
}

export default async function Article(props: Props) {
  const post = await getPost(props);
  return <main className="wrap journal article">
    <a className="text-link" href="/blog/">← Reecho Blog</a>
    <article>
      <header><time dateTime={post.date}>{displayDate(post.date)}</time><h1>{post.title}</h1></header>
      {post.paragraphs.map(paragraph => <p key={paragraph}>{paragraph}</p>)}
      {post.image && <Image {...post.image} className="article-image" sizes="(max-width: 44rem) 100vw, 42rem" />}
      {post.release && <footer><a href={repository + "/releases/tag/v" + post.release}>Reecho {post.release} on GitHub ↗</a></footer>}
    </article>
  </main>;
}
