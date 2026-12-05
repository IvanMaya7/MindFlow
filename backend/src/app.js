const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const authRoutes = require('./routes/auth.routes');
const errorHandler = require('./middlewares/error.middleware');
const journalRoutes = require("./routes/journal.routes");
const reportRoutes = require("./routes/report.routes");
const reportController = require("./controllers/report.controller");
const contactsRoutes = require("./routes/contacts.routes");
const profileRoutes = require('./routes/profile.routes');
const analysisRoutes = require('./routes/analysis.routes');
const iaConsent = require('./routes/iaConsent.routes');

const app = express();

app.use(helmet());
app.use(cors());
app.use(express.json());

app.use((req, res, next) => {
  console.log(`${new Date().toISOString()} ${req.method} ${req.url}`);
  next();
});

app.set('trust proxy', 1);

app.get('/health', (req, res) => res.json({ status: 'ok', service: 'auth-service' }));
app.use('/api/auth', authRoutes);
app.use("/api/journal", journalRoutes);
app.use("/api/reports", reportRoutes);
app.get("/r/:token", reportController.publicView);
app.use("/api/contacts", contactsRoutes);
app.use('/api/profile', profileRoutes);
app.use('/api/analysis', analysisRoutes);
app.use('/api/ai-consent', iaConsent);

app.use(errorHandler);

module.exports = app;
