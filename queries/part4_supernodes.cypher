// ============================================================
// Частина 4. Виявлення супервузлів
// ============================================================

// Запит 1. Вузли з найбільшою загальною кількістю зв’язків

MATCH (n)
WITH
  n,
  labels(n) AS nodeLabels,
  COUNT { (n)--() } AS degree
RETURN
  nodeLabels,
  CASE
    WHEN n:User
      THEN 'User ' + toString(n.userId)
    WHEN n:Movie
      THEN 'Movie ' + toString(n.movieId) + ': ' + n.title
    WHEN n:Genre
      THEN 'Genre: ' + n.name
    ELSE elementId(n)
  END AS node,
  degree
ORDER BY degree DESC, node
LIMIT 30;

// Запит 2. Розподіл ступенів вузлів окремо для кожного типу

MATCH (n)
WITH
  labels(n)[0] AS nodeType,
  COUNT { (n)--() } AS degree
RETURN
  nodeType,
  count(*) AS nodeCount,
  min(degree) AS minDegree,
  avg(degree) AS averageDegree,
  percentileCont(degree, 0.5) AS medianDegree,
  percentileCont(degree, 0.95) AS percentile95Degree,
  percentileCont(degree, 0.99) AS percentile99Degree,
  max(degree) AS maxDegree
ORDER BY maxDegree DESC;

// Запит 3. Вузли з найбільшим ступенем окремо для кожного типу

CALL {
  MATCH (m:Movie)
  WITH
    m,
    COUNT { (m)--() } AS degree
  ORDER BY degree DESC
  LIMIT 10
  RETURN
    1 AS typeOrder,
    'Movie' AS nodeType,
    'Movie ' + toString(m.movieId) + ': ' + m.title AS nodeDescription,
    degree

  UNION ALL

  MATCH (u:User)
  WITH
    u,
    COUNT { (u)--() } AS degree
  ORDER BY degree DESC
  LIMIT 10
  RETURN
    2 AS typeOrder,
    'User' AS nodeType,
    'User ' + toString(u.userId) AS nodeDescription,
    degree

  UNION ALL

  MATCH (g:Genre)
  WITH
    g,
    COUNT { (g)--() } AS degree
  RETURN
    3 AS typeOrder,
    'Genre' AS nodeType,
    'Genre: ' + g.name AS nodeDescription,
    degree
}
RETURN
  nodeType,
  nodeDescription,
  degree
ORDER BY
  typeOrder,
  degree DESC,
  nodeDescription;

// Запит 4. Прямий ступінь жанрових вузлів і розширення до оцінок

MATCH (g:Genre)<-[:HAS_GENRE]-(m:Movie)
OPTIONAL MATCH (m)<-[r:RATED]-(:User)
RETURN
  g.name AS genre,
  count(DISTINCT m) AS movieCount,
  count(r) AS ratingExpansionCount
ORDER BY ratingExpansionCount DESC, genre;
