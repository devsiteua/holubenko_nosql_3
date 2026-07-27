// ============================================================
// Частина 5. Графові алгоритми через GDS
// ============================================================

// ============================================================
// 5.1. PageRank на графі фільмів
// ============================================================

// ------------------------------------------------------------
// Крок 1.
// Матеріалізація зв’язків між спільно високо оціненими фільмами
// ------------------------------------------------------------

MATCH
  (m1:Movie)<-[r1:RATED]-(u:User)-[r2:RATED]->(m2:Movie)
WHERE
  r1.rating >= 4
  AND r2.rating >= 4
  AND m1.movieId < m2.movieId
WITH
  m1,
  m2,
  count(u) AS weight
WHERE
  COUNT { (m1)<-[:RATED]-() } > 20
  AND COUNT { (m2)<-[:RATED]-() } > 20
WITH
  m1,
  m2,
  weight
ORDER BY weight DESC
LIMIT 50000
MERGE (m1)-[co:CO_RATED]->(m2)
SET co.weight = weight
RETURN count(co) AS materializedPairs;

// ------------------------------------------------------------
// Крок 2.
// Створення GDS-проєкції графа фільмів
// ------------------------------------------------------------

CALL gds.graph.project(
  'movieGraph',
  'Movie',
  {
    CO_RATED: {
      orientation: 'UNDIRECTED',
      properties: 'weight'
    }
  }
)
YIELD
  graphName,
  nodeCount,
  relationshipCount
RETURN
  graphName,
  nodeCount,
  relationshipCount;

// ------------------------------------------------------------
// Крок 3.
// Зважений PageRank для графа фільмів
// ------------------------------------------------------------

CALL gds.pageRank.stream(
  'movieGraph',
  {
    maxIterations: 20,
    dampingFactor: 0.85,
    relationshipWeightProperty: 'weight'
  }
)
YIELD
  nodeId,
  score
WITH
  gds.util.asNode(nodeId) AS movie,
  score
RETURN
  movie.movieId AS movieId,
  movie.title AS title,
  movie.year AS year,
  score AS pageRankScore,
  COUNT { (movie)<-[:RATED]-() } AS ratingCount
ORDER BY
  pageRankScore DESC,
  ratingCount DESC,
  movieId
LIMIT 20;

// ------------------------------------------------------------
// Крок 4.
// Візуалізація зв’язків між 10 фільмами
// з найвищим PageRank
// ------------------------------------------------------------

CALL gds.pageRank.stream(
  'movieGraph',
  {
    maxIterations: 20,
    dampingFactor: 0.85,
    relationshipWeightProperty: 'weight'
  }
)
YIELD
  nodeId,
  score
WITH
  gds.util.asNode(nodeId) AS movie,
  score
ORDER BY
  score DESC,
  movie.movieId
LIMIT 10
WITH collect(movie) AS topMovies
UNWIND topMovies AS m1
MATCH (m1)-[co:CO_RATED]-(m2)
WHERE
  m2 IN topMovies
  AND m1.movieId < m2.movieId
RETURN
  m1,
  co,
  m2;

// ------------------------------------------------------------
// Крок 5.
// Видалення GDS-проєкції графа фільмів
// ------------------------------------------------------------

CALL gds.graph.drop('movieGraph')
YIELD graphName
RETURN graphName;

// ------------------------------------------------------------
// Крок 6.
// Видалення тимчасових зв’язків CO_RATED
// ------------------------------------------------------------

MATCH ()-[r:CO_RATED]->()
DELETE r
RETURN count(r) AS deletedRelationships;

// ============================================================
// 5.2. Виявлення спільнот користувачів алгоритмом Louvain
// ============================================================

// ------------------------------------------------------------
// Крок 1.
// Матеріалізація зв’язків між користувачами,
// які поставили оцінку 5 спільним фільмам
// ------------------------------------------------------------

MATCH
  (u1:User)-[r1:RATED]->(m:Movie)<-[r2:RATED]-(u2:User)
WHERE
  r1.rating = 5
  AND r2.rating = 5
  AND u1.userId < u2.userId
WITH
  u1,
  u2,
  count(m) AS weight
WITH
  u1,
  u2,
  weight
ORDER BY
  weight DESC,
  u1.userId,
  u2.userId
LIMIT 50000
MERGE (u1)-[sim:SIMILAR]->(u2)
SET sim.weight = weight
RETURN count(sim) AS materializedPairs;

// ------------------------------------------------------------
// Крок 2.
// Створення GDS-проєкції графа схожості користувачів
// ------------------------------------------------------------

CALL gds.graph.project(
  'userSimilarity',
  'User',
  {
    SIMILAR: {
      orientation: 'UNDIRECTED',
      properties: 'weight'
    }
  }
)
YIELD
  graphName,
  nodeCount,
  relationshipCount
RETURN
  graphName,
  nodeCount,
  relationshipCount;

// ------------------------------------------------------------
// Крок 3.
// Запуск зваженого Louvain і запис спільнот
// у властивість communityId
// ------------------------------------------------------------

CALL gds.louvain.write(
  'userSimilarity',
  {
    relationshipWeightProperty: 'weight',
    writeProperty: 'communityId'
  }
)
YIELD
  communityCount,
  modularity,
  modularities,
  ranLevels,
  nodePropertiesWritten
RETURN
  communityCount,
  modularity,
  modularities,
  ranLevels,
  nodePropertiesWritten;

// ------------------------------------------------------------
// Крок 4.
// Підрахунок розмірів спільнот і виведення
// 10 найбільших
// ------------------------------------------------------------

MATCH (u:User)
WITH
  u.communityId AS communityId,
  count(*) AS communitySize
WITH collect({
  communityId: communityId,
  communitySize: communitySize
}) AS communities
UNWIND communities AS community
WITH
  communities,
  community
ORDER BY
  community.communitySize DESC,
  community.communityId
WITH
  communities,
  collect(community)[0..10] AS topCommunities
UNWIND topCommunities AS community
RETURN
  community.communityId AS communityId,
  community.communitySize AS communitySize,
  size(communities) AS totalCommunities,
  size([
    item IN communities
    WHERE item.communitySize = 1
  ]) AS singletonCommunities,
  reduce(
    total = 0,
    item IN communities |
    total + item.communitySize
  ) AS totalUsers
ORDER BY
  communitySize DESC,
  communityId;

// ------------------------------------------------------------
// Крок 5.
// Три найпопулярніші жанри для кожної
// багатокористувацької спільноти
// ------------------------------------------------------------

MATCH (u:User)
WITH
  u.communityId AS communityId,
  count(*) AS communitySize
WHERE communitySize > 1

CALL {
  WITH communityId

  MATCH
    (member:User)-[r:RATED]->(m:Movie)-[:HAS_GENRE]->(g:Genre)
  WHERE
    member.communityId = communityId
    AND r.rating = 5

  WITH
    g.name AS genre,
    count(r) AS highRatingCount,
    count(DISTINCT m) AS distinctMovies

  ORDER BY
    highRatingCount DESC,
    distinctMovies DESC,
    genre

  LIMIT 3

  RETURN
    genre,
    highRatingCount,
    distinctMovies
}

RETURN
  communityId,
  communitySize,
  genre,
  highRatingCount,
  distinctMovies
ORDER BY
  communitySize DESC,
  communityId,
  highRatingCount DESC,
  distinctMovies DESC,
  genre;

// ------------------------------------------------------------
// Крок 6.
// Візуалізація найбільшої спільноти користувачів
// ------------------------------------------------------------

MATCH (u:User)
WHERE u.communityId = 4276
WITH
  u,
  COUNT { (u)-[:SIMILAR]-() } AS similarityDegree
ORDER BY
  similarityDegree DESC,
  u.userId
LIMIT 10
WITH collect(u) AS selectedUsers
UNWIND selectedUsers AS u1
MATCH (u1)-[sim:SIMILAR]-(u2)
WHERE
  u2 IN selectedUsers
  AND u1.userId < u2.userId
RETURN
  u1,
  sim,
  u2;

// ============================================================
// 5.3. Найкоротший шлях між користувачами
// ============================================================

// ------------------------------------------------------------
// Крок 1.
// Dijkstra для пар користувачів із чотирьох
// найбільших багатокористувацьких спільнот
// ------------------------------------------------------------

MATCH (u:User)
WITH
  u.communityId AS communityId,
  count(*) AS communitySize,
  min(u.userId) AS sourceUserId,
  max(u.userId) AS targetUserId
WHERE communitySize > 1
WITH
  communityId,
  communitySize,
  sourceUserId,
  targetUserId
ORDER BY
  communitySize DESC,
  communityId
LIMIT 4

MATCH (source:User {userId: sourceUserId})
MATCH (target:User {userId: targetUserId})

CALL gds.shortestPath.dijkstra.stream(
  'userSimilarity',
  {
    sourceNode: source,
    targetNode: target
  }
)
YIELD
  totalCost,
  nodeIds

WITH collect({
  communityId: communityId,
  communitySize: communitySize,
  sourceUserId: sourceUserId,
  targetUserId: targetUserId,
  pathLength: size(nodeIds) - 1,
  intermediateUsers: size(nodeIds) - 2,
  userPath: [
    nodeId IN nodeIds |
    gds.util.asNode(nodeId).userId
  ]
}) AS paths

UNWIND paths AS result

RETURN
  result.communityId AS communityId,
  result.communitySize AS communitySize,
  result.sourceUserId AS sourceUserId,
  result.targetUserId AS targetUserId,
  result.pathLength AS pathLength,
  result.intermediateUsers AS intermediateUsers,
  result.userPath AS userPath,
  reduce(
    total = 0,
    item IN paths |
    total + item.pathLength
  ) * 1.0 / size(paths) AS averagePathLength
ORDER BY
  communitySize DESC,
  communityId;

// ------------------------------------------------------------
// Крок 2.
// Видалення GDS-проєкції графа користувачів
// ------------------------------------------------------------

CALL gds.graph.drop('userSimilarity')
YIELD graphName
RETURN graphName;

// ------------------------------------------------------------
// Крок 3.
// Видалення тимчасових зв’язків SIMILAR
// ------------------------------------------------------------

MATCH ()-[r:SIMILAR]->()
DELETE r
RETURN count(r) AS deletedRelationships;

// ------------------------------------------------------------
// Крок 4.
// Видалення тимчасової властивості communityId
// ------------------------------------------------------------

MATCH (u:User)
REMOVE u.communityId
RETURN count(u) AS cleanedUsers;

