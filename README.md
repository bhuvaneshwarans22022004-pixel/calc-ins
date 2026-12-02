# 📱 Real-Time Chat, WebRTC Video Call & Media Sharing App

Full-stack real-time communication application built with **Flutter** (Frontend) and **Node.js + GraphQL + MongoDB + WebRTC** (Backend).

---

## ✨ Features

- 💬 **Real-time Messaging**: Instant text chat powered by GraphQL and WebSockets.
- 📹 **1-on-1 WebRTC Video Calling**: High-quality video and audio calling with camera toggling, front/rear camera switching, and mute/unmute controls.
- 📸 **Photo Sharing**: Image picker integration from gallery or camera with automatic preview and caching.
- 🔗 **Instagram Links Preview**: Automatic extraction and rendering of interactive rich preview cards for Instagram posts and reels.
- 🔐 **Authentication**: User registration, login, and secure JWT token-based authentication.
- ⚙️ **Configurable `.env` files**: Fully customizable environment files for both Backend and Frontend.

---

## 🏗️ Architecture

```
├── backend/
│   ├── .env                 # Server environment variables (Port, Mongo URI, JWT)
│   ├── .env.example
│   ├── src/
│   │   ├── config/db.js     # MongoDB connection setup
│   │   ├── graphql/         # GraphQL schema typeDefs & resolvers
│   │   ├── models/          # Mongoose models (User, Conversation, Message)
│   │   ├── routes/upload.js # Multer multipart photo upload API
│   │   ├── socket/          # WebRTC video call signaling & real-time events
│   │   ├── utils/           # Instagram link metadata parser & OpenGraph scraper
│   │   └── index.js         # Apollo Server & Socket.IO entrypoint
│   └── uploads/             # Static storage for shared media
│
└── mobile_app/
    ├── .env                 # App environment variables (API_BASE_URL, GRAPHQL_URL, SOCKET_URL)
    ├── .env.example
    └── lib/
        ├── models/          # User, Conversation, Message, and InstaData models
        ├── screens/         # Auth, Conversations, Chat, and Video Call screens
        ├── services/        # WebRTC, Socket.IO, GraphQL, and Photo Upload services
        ├── widgets/         # MessageBubble and InstaPreviewCard widgets
        └── main.dart        # Entrypoint with theme and provider setup
```

---

## 🚀 Getting Started

### 1. Prerequisites
- **Node.js** (v18+)
- **MongoDB** (local service or MongoDB Atlas connection string)
- **Flutter SDK** (v3.0+)

---

### 2. Backend Setup

1. Open a terminal in `backend/`:
   ```bash
   cd backend
   ```
2. Check or modify `backend/.env`:
   ```env
   PORT=5000
   MONGODB_URI=mongodb://127.0.0.1:27017/chat_videocall_db
   JWT_SECRET=super_secret_jwt_key_chat_app_2026_xyz
   BASE_URL=http://localhost:5000
   ```
3. Start the backend:
   ```bash
   npm start
   ```
   > Apollo GraphQL Sandbox will be available at: `http://localhost:5000/graphql`  
   > Photo uploads route: `http://localhost:5000/api/upload`

---

### 3. Flutter App Setup

1. Open a terminal in `mobile_app/`:
   ```bash
   cd mobile_app
   ```
2. Configure `mobile_app/.env` based on your testing target:
   - **For Android Emulator**:
     ```env
     API_BASE_URL=http://10.0.2.2:5000
     GRAPHQL_URL=http://10.0.2.2:5000/graphql
     SOCKET_URL=http://10.0.2.2:5000
     ```
   - **For Physical Devices (Same Wi-Fi network)**:
     ```env
     API_BASE_URL=http://<YOUR_COMPUTER_LAN_IP>:5000
     GRAPHQL_URL=http://<YOUR_COMPUTER_LAN_IP>:5000/graphql
     SOCKET_URL=http://<YOUR_COMPUTER_LAN_IP>:5000
     ```
   - **For Web / Desktop / iOS Simulator**:
     ```env
     API_BASE_URL=http://localhost:5000
     GRAPHQL_URL=http://localhost:5000/graphql
     SOCKET_URL=http://localhost:5000
     ```

3. Run the Flutter application:
   ```bash
   flutter run
   ```

