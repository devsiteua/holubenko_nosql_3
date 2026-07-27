// ============================================================
// Частина 3. Запити різної складності
// ============================================================

// Запит 1. Фільми жанру Thriller із середнім рейтингом вище 4.0

MATCH (m:Movie)-[:HAS_GENRE]->(:Genre {name: 'Thriller'})
MATCH (m)<-[r:RATED]-(:User)
WITH
  m,
  avg(r.rating) AS averageRating,
  count(r) AS ratingCount
WHERE averageRating > 4.0
RETURN
  m.movieId AS movieId,
  m.title AS title,
  m.year AS year,
  averageRating,
  ratingCount
ORDER BY averageRating DESC, ratingCount DESC, title;

// Запит 2. Користувачі, які поставили оцінку 5 більш ніж 50 фільмам

MATCH (u:User)-[r:RATED]->(:Movie)
WHERE r.rating = 5
WITH
  u,
  count(r) AS fiveStarRatingCount
WHERE fiveStarRatingCount > 50
RETURN
  u.userId AS userId,
  u.gender AS gender,
  u.age AS age,
  u.occupation AS occupation,
  fiveStarRatingCount
ORDER BY fiveStarRatingCount DESC, userId;

// Запит 3. Фільми, які користувачі 1 і 2 обидва оцінили не нижче ніж 4

MATCH
  (:User {userId: 1})-[r1:RATED]->(m:Movie)
  <-[r2:RATED]-(:User {userId: 2})
WHERE
  r1.rating >= 4
  AND r2.rating >= 4
RETURN
  m.movieId AS movieId,
  m.title AS title,
  m.year AS year,
  r1.rating AS user1Rating,
  r2.rating AS user2Rating
ORDER BY title, movieId;

// Запит 4. Середній рейтинг і кількість оцінок для кожного жанру

MATCH (g:Genre)<-[:HAS_GENRE]-(m:Movie)<-[r:RATED]-(:User)
WITH
  g,
  avg(r.rating) AS averageRating,
  count(r) AS ratingCount
RETURN
  g.name AS genre,
  averageRating,
  ratingCount
ORDER BY averageRating DESC, genre;

// Запит 5. Рекомендації для користувача на основі схожих користувачів

MATCH
  (target:User {userId: 1})-[targetRating:RATED]->(sharedMovie:Movie)
  <-[similarRating:RATED]-(similarUser:User)
WHERE
  targetRating.rating >= 4
  AND similarRating.rating >= 4
  AND similarUser <> target
WITH
  target,
  similarUser,
  count(DISTINCT sharedMovie) AS commonLikedMovies
WHERE commonLikedMovies >= 3

MATCH (similarUser)-[recommendation:RATED]->(candidate:Movie)
WHERE
  recommendation.rating >= 4
  AND NOT EXISTS {
    MATCH (target)-[:RATED]->(candidate)
  }

WITH
  candidate,
  count(DISTINCT similarUser) AS supportingUsers,
  avg(recommendation.rating) AS averageSimilarRating,
  sum(commonLikedMovies) AS recommendationScore
RETURN
  candidate.movieId AS movieId,
  candidate.title AS title,
  candidate.year AS year,
  supportingUsers,
  averageSimilarRating,
  recommendationScore
ORDER BY
  recommendationScore DESC,
  supportingUsers DESC,
  averageSimilarRating DESC,
  title
LIMIT 20;

// Запит 6. Найкоротший шлях між двома користувачами через фільми

MATCH path = shortestPath(
  (:User {userId: 1})-[:RATED*1..6]-(:User {userId: 2})
)
RETURN
  length(path) AS pathLength,
  [node IN nodes(path) |
    CASE
      WHEN node:User
        THEN 'User ' + toString(node.userId)
      WHEN node:Movie
        THEN 'Movie ' + toString(node.movieId) + ': ' + node.title
    END
  ] AS pathNodes,
  [relationship IN relationships(path) |
    relationship.rating
  ] AS ratings;
