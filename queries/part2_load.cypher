// ============================================================
// Частина 2. Завантаження даних
// ============================================================

// 1. Обмеження унікальності та індекси

CREATE CONSTRAINT user_id_unique IF NOT EXISTS
FOR (u:User)
REQUIRE u.userId IS UNIQUE;

CREATE CONSTRAINT movie_id_unique IF NOT EXISTS
FOR (m:Movie)
REQUIRE m.movieId IS UNIQUE;

CREATE CONSTRAINT genre_name_unique IF NOT EXISTS
FOR (g:Genre)
REQUIRE g.name IS UNIQUE;

// 2. Завантаження користувачів

LOAD CSV WITH HEADERS FROM 'file:///users.csv' AS row
MERGE (u:User {userId: toInteger(row.userId)})
SET
  u.gender = row.gender,
  u.age = toInteger(row.age),
  u.occupation = toInteger(row.occupation);

// 3. Завантаження фільмів

LOAD CSV WITH HEADERS FROM 'file:///movies.csv' AS row
MERGE (m:Movie {movieId: toInteger(row.movieId)})
SET
  m.title = trim(substring(row.title, 0, size(row.title) - 6)),
  m.year = toInteger(substring(row.title, size(row.title) - 5, 4));

// 4. Завантаження жанрів і зв’язків HAS_GENRE

LOAD CSV WITH HEADERS FROM 'file:///movies.csv' AS row
MATCH (m:Movie {movieId: toInteger(row.movieId)})
UNWIND split(row.genres, '|') AS genreName
MERGE (g:Genre {name: trim(genreName)})
MERGE (m)-[:HAS_GENRE]->(g);

// 5. Пакетне завантаження зв’язків RATED

CALL apoc.periodic.iterate(
  "
  LOAD CSV WITH HEADERS FROM 'file:///ratings.csv' AS row
  RETURN row
  ",
  "
  MATCH (u:User {userId: toInteger(row.userId)})
  MATCH (m:Movie {movieId: toInteger(row.movieId)})
  MERGE (u)-[r:RATED]->(m)
  SET
    r.rating = toInteger(row.rating),
    r.timestamp = toInteger(row.timestamp)
  ",
  {
    batchSize: 10000,
    parallel: false
  }
)
YIELD
  batches,
  total,
  timeTaken,
  committedOperations,
  failedOperations,
  failedBatches,
  retries,
  errorMessages
RETURN
  batches,
  total,
  timeTaken,
  committedOperations,
  failedOperations,
  failedBatches,
  retries,
  errorMessages;

// 6. Перевірка завантажених даних

CALL {
  MATCH (u:User)
  RETURN
    count(u) AS userCount,
    sum(
      CASE
        WHEN u.userId IS NULL
          OR u.gender IS NULL
          OR u.age IS NULL
          OR u.occupation IS NULL
        THEN 1
        ELSE 0
      END
    ) AS invalidUsers
}

CALL {
  MATCH (m:Movie)
  RETURN
    count(m) AS movieCount,
    sum(
      CASE
        WHEN m.movieId IS NULL
          OR m.title IS NULL
          OR trim(m.title) = ''
          OR m.year IS NULL
        THEN 1
        ELSE 0
      END
    ) AS invalidMovies
}

CALL {
  MATCH (g:Genre)
  RETURN
    count(g) AS genreCount,
    sum(
      CASE
        WHEN g.name IS NULL OR trim(g.name) = ''
        THEN 1
        ELSE 0
      END
    ) AS invalidGenres
}

CALL {
  MATCH ()-[r:RATED]->()
  RETURN
    count(r) AS ratedCount,
    sum(
      CASE
        WHEN r.rating IS NULL OR r.timestamp IS NULL
        THEN 1
        ELSE 0
      END
    ) AS invalidRatings
}

CALL {
  MATCH ()-[r:HAS_GENRE]->()
  RETURN count(r) AS hasGenreCount
}

RETURN
  userCount,
  invalidUsers,
  movieCount,
  invalidMovies,
  genreCount,
  invalidGenres,
  ratedCount,
  invalidRatings,
  hasGenreCount;

// 7. Перевірка відсутності дублікатів

CALL {
  MATCH (u:User)-[r:RATED]->(m:Movie)
  WITH u, m, count(r) AS relationshipCount
  WHERE relationshipCount > 1
  RETURN count(*) AS duplicateRatedPairs
}

CALL {
  MATCH (m:Movie)-[r:HAS_GENRE]->(g:Genre)
  WITH m, g, count(r) AS relationshipCount
  WHERE relationshipCount > 1
  RETURN count(*) AS duplicateGenrePairs
}

RETURN
  duplicateRatedPairs,
  duplicateGenrePairs;
