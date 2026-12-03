require('dotenv').config();
const http = require('http');
const path = require('path');
const express = require('express');
const cors = require('cors');
const { ApolloServer } = require('@apollo/server');
const { expressMiddleware } = require('@apollo/server/express4');
const jwt = require('jsonwebtoken');
const { Server: SocketIOServer } = require('socket.io');

const connectDB = require('./config/db');
const seedAdminUser = require('./admin/seedAdmin');
const typeDefs = require('./graphql/typeDefs');
const resolvers = require('./graphql/resolvers');
const uploadRouter = require('./routes/upload');
const setupSocketIO = require('./socket/callHandler');

async function startServer() {
  const app = express();
  const httpServer = http.createServer(app);

  // Initialize Socket.io
  const io = new SocketIOServer(httpServer, {
    cors: {
      origin: '*',
      methods: ['GET', 'POST'],
    },
  });

  // Setup WebRTC and Chat Socket Handlers
  const connectedUsers = setupSocketIO(io);

  // Connect to MongoDB and ensure admin user exists
  await connectDB();
  await seedAdminUser();

  // Middleware
  app.use(cors());
  app.use(express.json());
  app.use('/uploads', express.static(path.join(__dirname, '../uploads')));

  // REST API Routes
  app.use('/api/upload', uploadRouter);

  // Health check endpoint
  app.get('/health', (req, res) => {
    res.json({ status: 'ok', service: 'Chat & Video Call API' });
  });

  // Setup Apollo GraphQL Server
  const server = new ApolloServer({
    typeDefs,
    resolvers,
  });

  await server.start();

  app.use(
    '/graphql',
    expressMiddleware(server, {
      context: async ({ req }) => {
        const authHeader = req.headers.authorization || '';
        let userId = null;

        if (authHeader.startsWith('Bearer ')) {
          const token = authHeader.substring(7);
          try {
            const decoded = jwt.verify(token, process.env.JWT_SECRET);
            userId = decoded.userId;
          } catch (err) {
            // Invalid / expired token
          }
        }

        return { userId, io, connectedUsers };
      },
    })
  );

  const PORT = process.env.PORT || 5000;
  httpServer.listen(PORT, '0.0.0.0', () => {
    console.log(`🚀 Server ready at http://localhost:${PORT}/graphql`);
    console.log(`📸 Photo uploads available at http://localhost:${PORT}/api/upload`);
    console.log(`🔌 WebRTC Signaling active on port ${PORT}`);
  });
}

startServer().catch((err) => {
  console.error('Fatal error starting server:', err);
});

