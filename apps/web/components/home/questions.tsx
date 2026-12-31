import { questions } from '@/lib/questions'

export function Questions() {
  return (
    <section className="container flex flex-col gap-15" aria-labelledby="questions-title">
      <h2 className="text-title font-semibold text-balance text-center" id="questions-title">
        Questions and answers
      </h2>
      <div className="grid grid-cols-1 gap-x-6 gap-y-10 md:grid-cols-2">
        {questions.map(({ question, answer }) => (
          <article key={question} className="flex max-w-120 flex-col gap-2">
            <h3 className="font-semibold">{question}</h3>
            <p className="text-md text-pretty whitespace-pre-line text-muted">{answer}</p>
          </article>
        ))}
      </div>
    </section>
  )
}
